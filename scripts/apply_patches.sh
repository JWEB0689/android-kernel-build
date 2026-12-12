#!/bin/bash
# Integrate KernelSU / SUSFS / NoMount into a kernel tree, pinned, fail-loud.
# Env: KERNEL_DIR, KSU_VARIANT (off|official|next), SUSFS (true|false),
#      SUSFS_BRANCH, NOMOUNT (true|false)
# Any patch that does not apply cleanly aborts the build. No silent skips.
set -euo pipefail
cd "$KERNEL_DIR"
# YAML 1.1 parses unquoted off as boolean false; normalize defensively.
[ "$KSU_VARIANT" = "false" ] && KSU_VARIANT="off"
SUSFS_BRANCH="${SUSFS_BRANCH:-}"

KSU_OFFICIAL_TAG="v3.3.2"
KSU_NEXT_TAG="v3.4.2"
NOMOUNT_COMMIT="6849f00a342b80338fb4398765f75f014dbcd557"

apply_patch() { # patch_file [dir]
  local patch_file="$1" dir="${2:-$KERNEL_DIR}"
  echo "Applying $(basename "$patch_file") in $dir"
  if ! (cd "$dir" && patch -p1 --forward < "$patch_file"); then
    # Known upstream drift (Dec 2026): susfs 10_enable_susfs_for_ksu.patch
    # removes the manager-appid umount check in allowlist.c, but current
    # KernelSU already removed it — that single hunk rejects while the
    # desired end state is already present. Accept only that exact case.
    REJS=$(find "$dir" -name '*.rej' | sort)
    if [ "$REJS" = "$dir/kernel/policy/allowlist.c.rej" ]; then
      echo "NOTE: applying allowlist.c manager-check removal manually (context drift)"
      python3 - "$dir/kernel/policy/allowlist.c" <<'PYEOF'
import sys
p=sys.argv[1]; s=open(p).read()
i=s.index('bool ksu_uid_should_umount')
j=s.index('#ifdef CONFIG_KSU_DISABLE_POLICY', i)
seg=s[i:j]
seg=seg.replace("""    if (likely(ksu_is_manager_appid_valid()) && unlikely(ksu_get_manager_appid() == uid % PER_USER_RANGE)) {
        // we should not umount on manager!
        return false;
    }
""","")
assert 'ksu_is_manager_appid_valid' not in seg, 'manual allowlist edit failed'
open(p,'w').write(s[:i]+seg+s[j:])
PYEOF
      rm -f "$dir/kernel/policy/allowlist.c.rej" "$dir/kernel/policy/allowlist.c.orig"
      find "$dir" -name '*.orig' -delete
      return 0
    fi
    echo "ERROR: patch failed: $(basename "$patch_file") in $dir" >&2
    find "$dir" -name '*.rej' -print -exec head -60 {} \; >&2 || true
    exit 1
  fi
  if find "$dir" -name '*.rej' | grep -q .; then
    echo "ERROR: patch rejects after $(basename "$patch_file"):" >&2
    find "$dir" -name '*.rej' -print -exec head -60 {} \; >&2
    exit 1
  fi
}

# --- KernelSU (manual integration; no curl|bash) ---
if [ "$KSU_VARIANT" != "off" ]; then
  if [ "$KSU_VARIANT" = "official" ]; then
    git clone --depth 1 --branch "$KSU_OFFICIAL_TAG" https://github.com/tiann/KernelSU.git KernelSU
  elif [ "$KSU_VARIANT" = "next" ]; then
    git clone --depth 1 --branch "$KSU_NEXT_TAG" https://github.com/KernelSU-Next/KernelSU-Next.git KernelSU
  else
    echo "ERROR: unknown KSU_VARIANT '$KSU_VARIANT'" >&2; exit 1
  fi
  [ -d KernelSU/kernel ] || { echo "ERROR: KernelSU/kernel missing" >&2; exit 1; }
  ln -sfn ../KernelSU/kernel drivers/kernelsu
  grep -q 'kernelsu' drivers/Makefile || echo 'obj-$(CONFIG_KSU) += kernelsu/' >> drivers/Makefile
  grep -q 'drivers/kernelsu/Kconfig' drivers/Kconfig || \
    sed -i '/^endmenu/i source "drivers/kernelsu/Kconfig"' drivers/Kconfig
  echo "KernelSU ($KSU_VARIANT) integrated"
fi

# --- SUSFS (simonpunk upstream, branch must match kernel/KMI) ---
if [ "$SUSFS" = "true" ]; then
  [ "$KSU_VARIANT" != "off" ] || { echo "ERROR: SUSFS requires KernelSU (ksu_variant official/next)" >&2; exit 1; }
  [ -n "$SUSFS_BRANCH" ] || { echo "ERROR: SUSFS_BRANCH empty; profile/custom must name the susfs4ksu branch matching this kernel" >&2; exit 1; }
  git clone --depth 1 --branch "$SUSFS_BRANCH" https://gitlab.com/simonpunk/susfs4ksu.git ../susfs4ksu
  # shellcheck disable=SC2012
  SUSFS_PATCH=$(ls ../susfs4ksu/kernel_patches/50_add_susfs_in_*.patch)
  [ "$(echo "$SUSFS_PATCH" | wc -l)" = "1" ] || { echo "ERROR: expected exactly one SUSFS kernel patch, got: $SUSFS_PATCH" >&2; exit 1; }
  echo "susfs4ksu layout:"; ls ../susfs4ksu/kernel_patches/
  cp -r ../susfs4ksu/kernel_patches/fs/* fs/
  cp -r ../susfs4ksu/kernel_patches/include/* include/
  apply_patch "$(realpath "$SUSFS_PATCH")"
  if [ -f ../susfs4ksu/kernel_patches/KernelSU/10_enable_susfs_for_ksu.patch ]; then
    apply_patch "$(realpath ../susfs4ksu/kernel_patches/KernelSU/10_enable_susfs_for_ksu.patch)" "$KERNEL_DIR/KernelSU"
  fi
  echo "SUSFS ($SUSFS_BRANCH) integrated"
fi

# --- NoMount (manual integration at a pinned commit) ---
if [ "$NOMOUNT" = "true" ]; then
  git clone https://github.com/maxsteeel/nomount.git NoMount
  git -C NoMount checkout --quiet "$NOMOUNT_COMMIT"
  [ -d NoMount/kernel/src ] || { echo "ERROR: NoMount/kernel/src missing" >&2; exit 1; }
  ln -sfn ../NoMount/kernel/src fs/nomount
  grep -q 'nomount' fs/Makefile || echo 'obj-$(CONFIG_NOMOUNT) += nomount/' >> fs/Makefile
  grep -q 'fs/nomount/Kconfig' fs/Kconfig || \
    sed -i '/^endmenu/i source "fs/nomount/Kconfig"' fs/Kconfig
  echo "NoMount ($NOMOUNT_COMMIT) integrated"
fi
echo "All requested patches applied cleanly."
