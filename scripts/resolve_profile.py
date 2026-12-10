#!/usr/bin/env python3
"""Resolve a KernelForge Motorola device profile to build variables.

Inputs (env): DEVICE, CUSTOM_CODENAME, KERNEL_REPO, KERNEL_BRANCH,
DEFCONFIG, SUSFS_BRANCH. A known codename uses devices.json (explicit
overrides win). device=custom requires codename+repo+branch+defconfig.
Any other codename is BLOCKED: there is no universal Motorola kernel.

Writes KEY=VALUE lines to $GITHUB_ENV (or stdout) and profile.json.
"""
import json, os, re, sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
CODENAME_RE = re.compile(r"^[a-z0-9_]+$")

def fail(msg):
    print(f"::error::{msg}", file=sys.stderr)
    sys.exit(1)

def main():
    catalog = json.loads((ROOT / "devices.json").read_text())
    profiles = {p["codename"]: p for p in catalog["profiles"]}
    device = (os.environ.get("DEVICE") or "").strip().lower()
    if not device:
        fail("DEVICE is required (a codename from devices.json, or 'custom').")

    if device == "custom":
        codename = (os.environ.get("CUSTOM_CODENAME") or "").strip().lower()
        profile = {
            "codename": codename, "model": f"Custom Motorola ({codename})",
            "soc": "custom", "kernel_repo": "", "kernel_branch": "",
            "defconfig": "", "config_fragments": [], "image": "Image",
            "kernel_version": "custom", "kmi": "custom",
            "susfs_branch": "", "slot_device": True, "status": "custom-unverified",
        }
        missing = [k for k in ("CUSTOM_CODENAME", "KERNEL_REPO", "KERNEL_BRANCH", "DEFCONFIG")
                   if not (os.environ.get(k) or "").strip()]
        if missing:
            fail("Custom profile needs: " + ", ".join(missing) +
                 ". Supply your Motorola's kernel repo, branch, defconfig and codename.")
    elif device in profiles:
        profile = dict(profiles[device])
    else:
        known = ", ".join(sorted(profiles))
        fail(f"Unsupported codename '{device}'. KernelForge builds per-device kernels; "
             f"there is no universal Motorola kernel. Known profiles: {known}. "
             f"For any other Motorola, re-run with device=custom and supply "
             f"custom_codename + kernel_repo + kernel_branch + defconfig.")

    # Explicit overrides win over the catalog.
    for env, key in (("KERNEL_REPO", "kernel_repo"), ("KERNEL_BRANCH", "kernel_branch"),
                     ("DEFCONFIG", "defconfig"), ("SUSFS_BRANCH", "susfs_branch")):
        val = (os.environ.get(env) or "").strip()
        if val:
            profile[key] = val
    if (os.environ.get("CONFIG_FRAGMENTS") or "").strip():
        profile["config_fragments"] = [f.strip() for f in
                                        os.environ["CONFIG_FRAGMENTS"].split(",") if f.strip()]

    if not CODENAME_RE.match(profile["codename"]):
        fail(f"Invalid codename '{profile['codename']}' (lowercase letters/digits/underscore).")
    if not profile["kernel_repo"].startswith("https://github.com/"):
        fail("kernel_repo must be an https://github.com/ URL.")
    for key in ("kernel_branch", "defconfig"):
        if not profile[key] or ".." in profile[key]:
            fail(f"Invalid {key}: '{profile[key]}'")

    out = {
        "CODENAME": profile["codename"], "MODEL": profile["model"], "SOC": profile["soc"],
        "KERNEL_REPO": profile["kernel_repo"], "KERNEL_BRANCH": profile["kernel_branch"],
        "DEFCONFIG": profile["defconfig"],
        "CONFIG_FRAGMENTS": ",".join(profile.get("config_fragments", [])),
        "IMAGE_NAME": profile.get("image", "Image"),
        "KERNEL_VERSION": profile.get("kernel_version", ""),
        "KMI": profile.get("kmi", ""), "SUSFS_BRANCH": profile.get("susfs_branch", ""),
        "SLOT_DEVICE": "1" if profile.get("slot_device", True) else "0",
        "PROFILE_STATUS": profile.get("status", ""),
    }
    (ROOT / "profile.json").write_text(json.dumps(profile, indent=2) + "\n")
    lines = "\n".join(f"{k}={v}" for k, v in out.items()) + "\n"
    env_file = os.environ.get("GITHUB_ENV")
    if env_file:
        with open(env_file, "a") as f:
            f.write(lines)
    print(lines, end="")
    print(f"Resolved {profile['codename']} ({profile['model']}, {profile['status']}) "
          f"from {profile['kernel_repo']}@{profile['kernel_branch']} {profile['defconfig']}")

if __name__ == "__main__":
    main()
