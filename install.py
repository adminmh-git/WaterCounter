"""Build, install and release Water Counter.

    python -I install.py              zip to dist/ + copy into the WoW Forever AddOns folder
    python -I install.py --release    the same, then a GitHub release (tag v<version>) with the zip
                                      and release.json (WowUp-CF "Install from URL")

The version comes from WaterCounter/WaterCounter.toc. An existing installed copy is moved to
D:/Stuff/wow/WaterCounter_backup-<timestamp> first.
"""
import json
import os
import re
import shutil
import subprocess
import sys
import time
import zipfile

ROOT = os.path.dirname(os.path.abspath(__file__))
SRC = os.path.join(ROOT, "WaterCounter")
DIST = os.path.join(ROOT, "dist")
ADDONS = r"D:\Games\World of Warcraft\_forever_\Interface\AddOns"
REPO = "adminmh-git/WaterCounter"


def version():
    toc = open(os.path.join(SRC, "WaterCounter.toc"), encoding="utf-8").read()
    return re.search(r"^## Version:\s*(\S+)", toc, re.M).group(1)


def build(ver):
    os.makedirs(DIST, exist_ok=True)
    name = f"WaterCounter-{ver}-forever.zip"
    path = os.path.join(DIST, name)
    with zipfile.ZipFile(path, "w", zipfile.ZIP_DEFLATED) as z:
        for base, _, files in os.walk(SRC):
            for f in files:
                full = os.path.join(base, f)
                z.write(full, os.path.join("WaterCounter", os.path.relpath(full, SRC)))
    meta = {"releases": [{"name": "WaterCounter", "version": ver, "filename": name, "nolib": False,
                          "metadata": [{"flavor": "forever", "interface": 16001}]}]}
    with open(os.path.join(DIST, "release.json"), "w", encoding="utf-8") as fh:
        json.dump(meta, fh, indent=2)
    return path


def install():
    target = os.path.join(ADDONS, "WaterCounter")
    if os.path.isdir(target):
        backup = os.path.join(os.path.dirname(ROOT), "WaterCounter_backup-" + time.strftime("%Y%m%d-%H%M%S"))
        shutil.move(target, backup)
        print("old copy moved to", backup)
    shutil.copytree(SRC, target)
    print("installed to", target)


def release(ver, zip_path, notes):
    tag = "v" + ver
    subprocess.run(["git", "tag", "-f", tag], cwd=ROOT, check=True)
    subprocess.run(["git", "push", "origin", tag, "--force"], cwd=ROOT, check=True)
    subprocess.run(["gh", "release", "create", tag, zip_path, os.path.join(DIST, "release.json"),
                    "-R", REPO, "--title", f"Water Counter {ver}", "--notes", notes], cwd=ROOT, check=True)


def changelog_notes(ver):
    text = open(os.path.join(ROOT, "CHANGELOG.md"), encoding="utf-8").read()
    m = re.search(r"^## " + re.escape(ver) + r"[^\n]*\n(.*?)(?=^## |\Z)", text, re.M | re.S)
    return m.group(1).strip() if m else f"Water Counter {ver}"


if __name__ == "__main__":
    ver = version()
    z = build(ver)
    print("built", z)
    install()
    if "--release" in sys.argv:
        release(ver, z, changelog_notes(ver))
