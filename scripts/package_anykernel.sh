#!/bin/bash
# Package a real kernel Image into a genuine AnyKernel3 ZIP.
# Usage: package_anykernel.sh AK3_DIR IMAGE CODENAME SLOT_DEVICE OUT_ZIP [DTB] [DTBO]
# AK3_DIR must be a checkout of osm0sis/AnyKernel3 (anykernel.sh + META-INF).
set -euo pipefail

AK3_DIR="$1"; IMAGE="$2"; CODENAME="$3"; SLOT_DEVICE="${4:-1}"; OUT_ZIP="$5"
DTB="${6:-}"; DTBO="${7:-}"

[ -f "$AK3_DIR/anykernel.sh" ] || { echo "ERROR: $AK3_DIR/anykernel.sh missing — not an AnyKernel3 tree" >&2; exit 1; }
[ -d "$AK3_DIR/META-INF" ] || { echo "ERROR: $AK3_DIR/META-INF missing — not an AnyKernel3 tree" >&2; exit 1; }
[ -f "$IMAGE" ] || { echo "ERROR: kernel image not found: $IMAGE" >&2; exit 1; }
SIZE=$(stat -c%s "$IMAGE")
[ "$SIZE" -gt 1000000 ] || { echo "ERROR: kernel image suspiciously small ($SIZE bytes); refusing to package" >&2; exit 1; }

# Resolve to absolute paths before cd — callers pass workspace-relative
# paths (kernel/out/.../Image) that break once inside the AK3 tree.
IMAGE=$(realpath "$IMAGE")
OUT_ZIP=$(realpath -m "$OUT_ZIP")
[ -n "$DTB" ] && [ -f "$DTB" ] && DTB=$(realpath "$DTB")
[ -n "$DTBO" ] && [ -f "$DTBO" ] && DTBO=$(realpath "$DTBO")
[ -n "${VENDOR_DLKM:-}" ] && [ -f "$VENDOR_DLKM" ] && VENDOR_DLKM=$(realpath "$VENDOR_DLKM")
[ -n "${SYSTEM_DLKM:-}" ] && [ -f "$SYSTEM_DLKM" ] && SYSTEM_DLKM=$(realpath "$SYSTEM_DLKM")

cd "$AK3_DIR"
# Device check ON, locked to this codename only. A kernel for one Motorola
# must never flash on another.
sed -i \
  -e "s|^kernel.string=.*|kernel.string=KernelForge ${CODENAME}|" \
  -e "s|^do.devicecheck=.*|do.devicecheck=1|" \
  -e "s|^do.modules=.*|do.modules=0|" \
  -e "s|^do.systemless=.*|do.systemless=1|" \
  -e "s|^do.cleanup=.*|do.cleanup=1|" \
  -e "s|^do.cleanuponabort=.*|do.cleanuponabort=1|" \
  -e "s|^device.name1=.*|device.name1=${CODENAME}|" \
  -e "s|^device.name2=.*|device.name2=|" \
  -e "s|^device.name3=.*|device.name3=|" \
  -e "s|^device.name4=.*|device.name4=|" \
  -e "s|^device.name5=.*|device.name5=|" \
  -e "s|^BLOCK=.*|BLOCK=boot;|" \
  -e "s|^IS_SLOT_DEVICE=.*|IS_SLOT_DEVICE=${SLOT_DEVICE};|" \
  -e "s|^RAMDISK_COMPRESSION=.*|RAMDISK_COMPRESSION=auto;|" \
  anykernel.sh
grep -q "^device.name1=${CODENAME}$" anykernel.sh || { echo "ERROR: device check not set to ${CODENAME}" >&2; exit 1; }
grep -q "^do.devicecheck=1$" anykernel.sh || { echo "ERROR: do.devicecheck not enabled" >&2; exit 1; }
grep -q "^BLOCK=boot;$" anykernel.sh || { echo "ERROR: BLOCK not set to boot (template vars are uppercase)" >&2; exit 1; }
grep -q "^IS_SLOT_DEVICE=${SLOT_DEVICE};$" anykernel.sh || { echo "ERROR: IS_SLOT_DEVICE not set" >&2; exit 1; }

# GKI / init_boot devices: kernel lives in boot, ramdisk in init_boot.
# Use split_boot + flash_boot (skip ramdisk unpack/repack) and drop the
# template's Galaxy Nexus ramdisk patches entirely.
python3 - <<'PYEOF'
import re
s = open("anykernel.sh").read()
s = s.replace("dump_boot; # use split_boot to skip ramdisk unpack, e.g. for devices with init_boot ramdisk",
              "split_boot; # GKI/init_boot: do not unpack ramdisk")
s = s.replace("write_boot; # use flash_boot to skip ramdisk repack, e.g. for devices with init_boot ramdisk",
              "flash_boot;\nflash_generic vendor_dlkm;\nflash_generic system_dlkm;\nflash_generic dtbo;")
# Remove template ramdisk patch block between boot_attributes section end and write/flash
s = re.sub(r"# init\.rc.*?(?=flash_boot;)", "", s, flags=re.S)
open("anykernel.sh", "w").write(s)
PYEOF
grep -q "^split_boot;" anykernel.sh || { echo "ERROR: split_boot not set" >&2; exit 1; }
grep -q "^flash_boot;" anykernel.sh || { echo "ERROR: flash_boot not set" >&2; exit 1; }
! grep -q "init.tuna" anykernel.sh || { echo "ERROR: template tuna patches still present" >&2; exit 1; }

rm -f Image Image.gz Image.gz-dtb Image.lz4 dtb dtbo.img vendor_dlkm.img system_dlkm.img
[ -n "${VENDOR_DLKM:-}" ] && [ -f "$VENDOR_DLKM" ] && cp "$VENDOR_DLKM" vendor_dlkm.img
[ -n "${SYSTEM_DLKM:-}" ] && [ -f "$SYSTEM_DLKM" ] && cp "$SYSTEM_DLKM" system_dlkm.img
cp "$IMAGE" "Image"
[ -n "$DTB" ] && [ -f "$DTB" ] && cp "$DTB" dtb
[ -n "$DTBO" ] && [ -f "$DTBO" ] && cp "$DTBO" dtbo.img

# Only flash partition images actually present in the ZIP.
[ -f vendor_dlkm.img ] || sed -i '/^flash_generic vendor_dlkm;$/d' anykernel.sh
[ -f system_dlkm.img ] || sed -i '/^flash_generic system_dlkm;$/d' anykernel.sh
[ -f dtbo.img ] || sed -i '/^flash_generic dtbo;$/d' anykernel.sh

rm -f "$OUT_ZIP"
zip -r9 "$OUT_ZIP" . -x '.git/*' >/dev/null
# Validate structure before anyone downloads this.
LISTING=$(unzip -l "$OUT_ZIP")
for entry in anykernel.sh META-INF/com/google/android/update-binary Image; do
  grep -q " ${entry}$" <<<"$LISTING" || { echo "ERROR: ZIP missing $entry" >&2; exit 1; }
done
echo "Packaged $OUT_ZIP ($(stat -c%s "$OUT_ZIP") bytes, Image $SIZE bytes, device=${CODENAME})"
sha256sum "$OUT_ZIP"
