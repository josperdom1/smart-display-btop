#!/usr/bin/env python3
"""Dump the machine's hardware description to hardware.json.

The SMBIOS tables need root to read, but the values never change, so they are
collected once here and cached. The monitor then reads the cache without any
privilege. Run it again after a hardware change:

    sudo .venv/bin/python tools/hwinfo.py
"""

import json
import os
import re
import subprocess
import sys
from pathlib import Path

OUTPUT = Path(__file__).resolve().parent.parent / "hardware.json"


def dmi(path):
    try:
        return Path(path).read_text(encoding="utf-8").strip()
    except OSError:
        return ""


def dmidecode(args):
    try:
        out = subprocess.run(["dmidecode", *args], capture_output=True, text=True, timeout=20).stdout
    except (OSError, subprocess.SubprocessError):
        return ""
    return out


def clean(text):
    text = text.replace("(R)", "").replace("(TM)", "")
    text = re.sub(r"\s+", " ", text).strip()
    return text


def main():
    info = {}

    # CPU
    cpu_model = ""
    with open("/proc/cpuinfo", encoding="utf-8") as handle:
        for line in handle:
            if line.startswith("model name"):
                cpu_model = clean(line.split(":", 1)[1])
                break
    info["cpu_model"] = cpu_model
    info["cpu_threads"] = os.cpu_count() or 0
    try:
        cores = set()
        for cpu in sorted(Path("/sys/devices/system/cpu").glob("cpu[0-9]*")):
            core_id = cpu / "topology/core_id"
            package_id = cpu / "topology/physical_package_id"
            if core_id.exists():
                cores.add((core_id.read_text().strip(), package_id.read_text().strip() if package_id.exists() else "0"))
        info["cpu_cores"] = len(cores) or info["cpu_threads"]
    except OSError:
        info["cpu_cores"] = info["cpu_threads"]

    # Board
    info["board_vendor"] = dmi("/sys/class/dmi/id/board_vendor")
    info["board_name"] = dmi("/sys/class/dmi/id/board_name")
    info["bios_version"] = dmi("/sys/class/dmi/id/bios_version")

    # Memory
    raw = dmidecode(["-t", "17"])
    modules = []
    for block in raw.split("Memory Device")[1:]:
        size = re.search(r"Size:\s+(\d+ [GM]iB)", block)
        if not size:
            continue
        locator = re.search(r"Locator:\s+(.+)", block)
        part = re.search(r"Part Number:\s+(.+)", block)
        maker = re.search(r"Manufacturer:\s+(.+)", block)
        speed = re.search(r"Configured Memory Speed:\s+(.+)", block)
        modules.append(
            {
                "size": size.group(1),
                "slot": clean(locator.group(1)) if locator else "",
                "part": clean(part.group(1)) if part else "",
                "manufacturer": clean(maker.group(1)) if maker else "",
                "speed": clean(speed.group(1)) if speed else "",
            }
        )
    info["ram_modules"] = modules
    if modules:
        makers = {m["manufacturer"] for m in modules if m["manufacturer"]}
        parts = {m["part"] for m in modules if m["part"]}
        speeds = {m["speed"] for m in modules if m["speed"]}
        info["ram_model"] = " ".join(sorted(makers)) + " " + " ".join(sorted(parts)) if parts else " ".join(sorted(makers))
        info["ram_speed"] = "DDR5-" + " ".join(sorted(speeds)).replace(" MT/s", "") if speeds else ""
        info["ram_count"] = len(modules)

    # Storage
    storages = []
    for device in sorted(Path("/sys/block").glob("*/device/model")):
        name = device.read_text(encoding="utf-8").strip()
        if name:
            storages.append(name)
    info["storage"] = storages

    OUTPUT.write_text(json.dumps(info, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    print(f"Wrote {OUTPUT}")
    print(json.dumps(info, indent=2, ensure_ascii=False))
    return 0


if __name__ == "__main__":
    sys.exit(main())
