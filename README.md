# KernelForge — Motorola Kernel Builder

Real per-device Android kernel builds for Motorola phones, driven by
GitHub Actions. Companion app: [KernelForge-App](https://github.com/JWEB0689/KernelForge-App).

**There is no universal Motorola kernel.** Every build targets one exact
codename, from that device's own kernel source and defconfig, and the
AnyKernel3 ZIP device-checks the codename before flashing. Unknown
codenames are blocked. Any other Motorola can be built through the
**custom profile** path if you supply its kernel repo, branch, defconfig
and codename.

## Device profiles (`devices.json`)

Starter catalog (LineageOS `lineage-23.2` kernel trees; repo + branch +
defconfig + config fragments verified to exist 2026-12-09):

| Codename | Device | SoC | Kernel |
|---|---|---|---|
| rtwo | Edge+ (2023) / Edge 40 Pro / Moto X40 | SM8550 | 5.15 GKI |
| eqs | Edge 30 Ultra | SM8475 | 5.10 GKI |
| fogos | Moto G34 5G | SM6375 | 5.4 |
| bangkk | Moto G84 5G | SM6375 | 5.4 |
| dubai | Edge 30 | SM7325-AE | 5.4 |
| berlin | Edge 20 | SM7325 | 5.4 |
| devon | Moto G32 | SM6225 | 4.19 |
| hawao | Moto G42 | SM6225 | 4.19 |
| nio | Edge S / Moto G100 | SM8250 | 4.19 |

Status is **source-verified, not device-tested**: nobody has compiled and
flashed these profiles on hardware yet. First run of each profile is the
proof; a failed patch or compile fails the workflow loudly (no fake
success, no placeholder image).

Moto G Play (2024) `fogna` has no verified LineageOS kernel source, so it
is custom-profile only. Never flash a kernel built for another codename.

## Run a build

Actions → **KernelForge — Motorola Kernel Builder** → Run workflow:

- `device`: profile codename, or `custom`
- custom only: `custom_codename`, `kernel_repo`, `kernel_branch`, `defconfig`
  (optional `config_fragments`, `susfs_branch`)
- `ksu_variant`: `off` / `official` (tiann/KernelSU v3.3.1) / `next` (KernelSU-Next v3.4.2)
- `susfs`: SUSFS from gitlab.com/simonpunk/susfs4ksu, branch per profile KMI (requires KernelSU)
- `nomount`: NoMount (maxsteeel/nomount, pinned commit)
- `bbr`: TCP BBR default congestion control

The workflow clones the real kernel source, fetches pinned AOSP Clang
(`clang-r536225`), applies patches fail-loud, builds with the profile
defconfig + fragments, verifies a real `Image`, packages a genuine
AnyKernel3 ZIP (osm0sis/AnyKernel3, device check locked to the codename,
dtb/dtbo included only if the build produced them), validates the ZIP
structure, and uploads it with a `.sha256` as a workflow artifact.

Suggested first test: `device=rtwo`, `ksu_variant=official`, `susfs=true`,
`nomount=false`, `bbr=true` — or first prove the base build with
`ksu_variant=off`, `susfs=false`.

## Before flashing

- **Back up `boot` and `vendor_boot`** (and `dtbo` if present) from your
  current ROM. A wrong or broken kernel = bootloop; the backup is the way back.
- Flash only the ZIP built for your exact codename, matching your ROM/Android version.
- Kernel modules (vendor/system_dlkm) are not rebuilt here; on GKI devices
  the stock modules must match the kernel KMI.

## Add a Motorola profile

Add an entry to `devices.json` (codename, model, SoC, kernel repo/branch,
defconfig, config fragments, image name, kernel version/KMI, SUSFS branch,
LineageOS wiki link), add the codename to the workflow `device` options,
and mirror the catalog in KernelForge-App `src/lib/devices.json`.
Verify repo+branch+defconfig actually exist before claiming support.

## Links

- App: https://github.com/JWEB0689/KernelForge-App
- AnyKernel3: https://github.com/osm0sis/AnyKernel3
- KernelSU: https://github.com/tiann/KernelSU · KernelSU-Next: https://github.com/KernelSU-Next/KernelSU-Next
- SUSFS: https://gitlab.com/simonpunk/susfs4ksu
- NoMount: https://github.com/maxsteeel/nomount
- LineageOS devices: https://wiki.lineageos.org/devices/

## Local tests

`bash scripts/test_local.sh` — profile resolution (known/custom/blocked)
and AnyKernel3 packaging against a fixture. The fixture image is test-only
and is never shipped.

## License

GPL-3.0 — kernel source and bundled components retain their upstream licenses.
