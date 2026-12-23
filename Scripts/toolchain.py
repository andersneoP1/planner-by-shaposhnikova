"""Choose an installed stable Xcode and compatible iPhone runtime, without changing global defaults."""
import glob
import json
import os
import plistlib
import re
import subprocess
import sys


def run(*args, **env):
    return subprocess.check_output(args, text=True, env={**os.environ, **env}).strip()


def version(value):
    return tuple(map(int, re.findall(r"\d+", value)))


if sys.argv[1] in ("xcode", "iphone"):
    sdk_name = "iphoneos" if sys.argv[1] == "iphone" else "iphonesimulator"
    found = []
    for app in glob.glob("/Applications/Xcode*.app"):
        if re.search(r"beta|preview|rc", app, re.I):
            continue
        path = os.path.realpath(app)
        if re.search(r"beta|preview|rc", path, re.I):
            continue
        try:
            with open(path + "/Contents/Info.plist", "rb") as info:
                xcode = version(plistlib.load(info)["CFBundleShortVersionString"])
            if xcode >= (26,):
                found.append((xcode, path + "/Contents/Developer"))
        except (OSError, KeyError, plistlib.InvalidFileException):
            continue
    for _, path in sorted(set(found), reverse=True):
        try:
            sdk = version(run("xcrun", "--sdk", sdk_name, "--show-sdk-version", DEVELOPER_DIR=path))
            if sdk >= (26,):
                print(path)
                break
        except subprocess.CalledProcessError:
            continue
    else:
        sys.exit("Install a stable Xcode with iOS 26+ SDK")
else:
    devices = json.loads(run("xcrun", "simctl", "list", "devices", "available", "-j"))["devices"]
    phones = [(version(runtime.split("iOS-")[-1]), d["name"], d["udid"])
              for runtime, entries in devices.items() if "iOS-" in runtime
              for d in entries if d["name"].startswith("iPhone") and d["isAvailable"]]
    compatible = [phone for phone in phones if phone[0] >= (26,)]
    if not compatible:
        sys.exit("Install an iOS 26+ iPhone Simulator runtime")
    print(max(compatible)[2])
