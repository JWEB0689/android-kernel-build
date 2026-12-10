#!/bin/bash
# Local fixture tests: profile resolution + AnyKernel3 packaging logic.
# The dummy image here is a TEST FIXTURE ONLY — never shipped or flashed.
set -euo pipefail
cd "$(dirname "$0")/.."
TMP=$(mktemp -d); trap 'rm -rf "$TMP"' EXIT

echo "== known profile resolves"
DEVICE=rtwo python3 scripts/resolve_profile.py | grep -q '^CODENAME=rtwo$'
DEVICE=fogos python3 scripts/resolve_profile.py | grep -q 'android_kernel_motorola_sm6375'

echo "== unknown codename is blocked"
if DEVICE=notaphone python3 scripts/resolve_profile.py 2>/dev/null; then
  echo "FAIL: unknown codename was not blocked"; exit 1
fi

echo "== custom profile requires all fields, then resolves"
if DEVICE=custom CUSTOM_CODENAME=fogna python3 scripts/resolve_profile.py 2>/dev/null; then
  echo "FAIL: incomplete custom profile was not blocked"; exit 1
fi
DEVICE=custom CUSTOM_CODENAME=fogna \
  KERNEL_REPO=https://github.com/example/kernel KERNEL_BRANCH=main \
  DEFCONFIG=vendor/fogna_defconfig \
  python3 scripts/resolve_profile.py | grep -q '^CODENAME=fogna$'

echo "== packaging produces a valid, device-locked ZIP"
mkdir -p "$TMP/ak3/META-INF/com/google/android"
cat > "$TMP/ak3/anykernel.sh" <<'EOF'
kernel.string=AnyKernel3
do.devicecheck=0
do.modules=1
do.systemless=0
do.cleanup=0
do.cleanuponabort=0
device.name1=
device.name2=
device.name3=
device.name4=
device.name5=
block=/dev/block/platform/omap/omap_hsmmc.0/by-name/boot
is_slot_device=auto
ramdisk_compression=auto
EOF
touch "$TMP/ak3/META-INF/com/google/android/update-binary"
head -c 2000000 /dev/zero > "$TMP/Image"   # fixture only
bash scripts/package_anykernel.sh "$TMP/ak3" "$TMP/Image" rtwo 1 "$TMP/out.zip"
unzip -p "$TMP/out.zip" anykernel.sh | grep -q '^device.name1=rtwo$'
unzip -p "$TMP/out.zip" anykernel.sh | grep -q '^do.devicecheck=1$'
unzip -l "$TMP/out.zip" | grep -q ' Image$'

echo "== packaging refuses a tiny/placeholder image"
echo "placeholder text" > "$TMP/tiny"
if bash scripts/package_anykernel.sh "$TMP/ak3" "$TMP/tiny" rtwo 1 "$TMP/bad.zip" 2>/dev/null; then
  echo "FAIL: placeholder image was packaged"; exit 1
fi

echo "ALL LOCAL TESTS PASSED"
