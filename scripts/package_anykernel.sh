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
  -e "s|^block=.*|block=boot|" \
  -e "s|^is_slot_device=.*|is_slot_device=${SLOT_DEVICE}|" \
  -e "s|^ramdisk_compression=.*|ramdisk_compression=auto|" \
  anykernel.sh
grep -q "^device.name1=${CODENAME}$" anykernel.sh || { echo "ERROR: device check not set to ${CODENAME}" >&2; exit 1; }
grep -q "^do.devicecheck=1$" anykernel.sh || { echo "ERROR: do.devicecheck not enabled" >&2; exit 1; }

rm -f Image Image.gz Image.gz-dtb Image.lz4 dtb dtbo.img
cp "$IMAGE" "Image"
[ -n "$DTB" ] && [ -f "$DTB" ] && cp "$DTB" dtb
[ -n "$DTBO" ] && [ -f "$DTBO" ] && cp "$DTBO" dtbo.img

rm -f "$OUT_ZIP"
zip -r9 "$OUT_ZIP" . -x '.git/*' >/dev/null
# Validate structure before anyone downloads this.
LISTING=$(unzip -l "$OUT_ZIP")
for entry in anykernel.sh META-INF/com/google/android/update-binary Image; do
  grep -q " ${entry}$" <<<"$LISTING" || { echo "ERROR: ZIP missing $entry" >&2; exit 1; }
done
echo "Packaged $OUT_ZIP ($(stat -c%s "$OUT_ZIP") bytes, Image $SIZE bytes, device=${CODENAME})"
sha256sum "$OUT_ZIP"
