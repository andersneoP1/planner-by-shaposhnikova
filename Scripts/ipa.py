"""Package the unsigned iOS product and verify it again after download. Python 3.9+."""
import argparse
import os
import plistlib
import stat
import struct
import tempfile
import zipfile
from pathlib import Path

PREFIX = "Payload/Luma.app/"
APP_ID = "com.andersneop1.luma"
OMIT = {"PlugIns", "_CodeSignature", "embedded.mobileprovision", "SC_Info", "Watch"}


def require(condition, message):
    if not condition:
        raise ValueError(message)


def verify_binary(binary):
    # A thin arm64 MH_EXECUTE is not enough. An arm64 simulator binary has a different platform.
    magic, cpu, _, kind, count, size, _, _ = struct.unpack_from("<8I", binary)
    require((magic, cpu, kind) == (0xFEEDFACF, 0x0100000C, 2), "Expected a thin arm64 Mach-O executable")
    pos = 32
    require(pos + size <= len(binary), "Truncated load commands")
    for _ in range(count):
        command, length = struct.unpack_from("<II", binary, pos)
        require(length >= 8 and pos + length <= 32 + size, "Malformed load command")
        if command == 0x32:  # LC_BUILD_VERSION
            require(length >= 24 and struct.unpack_from("<I", binary, pos + 8)[0] == 2, "Expected PLATFORM_IOS")
            return
        pos += length
    raise ValueError("Missing iOS build version")


def verify(path):
    with zipfile.ZipFile(path) as ipa:
        require(ipa.testzip() is None, "Damaged IPA")
        names = ipa.namelist()
        require(len(names) == len(set(names)), "Duplicate paths")
        for name in names:
            parts = name[len(PREFIX):].split("/")
            require(name.startswith(PREFIX) and ".." not in parts and parts[0] not in OMIT, f"Unexpected path {name}")
        info = plistlib.loads(ipa.read(PREFIX + "Info.plist"))
        require(info["CFBundleIdentifier"] == APP_ID and info["CFBundleExecutable"] == "Luma", "Unexpected app")
        require(info.get("CFBundleSupportedPlatforms") == ["iPhoneOS"], "Not an iPhoneOS build")
        require(info.get("MinimumOSVersion", "").split(".")[0] == "26", "Unexpected deployment target")
        require(not info.get("NSSupportsLiveActivities"), "Unexpected Live Activities flag")
        require(info.get("CloudCapable") == info.get("GroupCapable") == "NO", "External capabilities enabled")
        for file in ("Assets.car", "PrivacyInfo.xcprivacy", "en.lproj/Localizable.strings", "ru.lproj/Localizable.strings"):
            require(ipa.getinfo(PREFIX + file).file_size > 0, f"Missing {file}")
        for resource in info.get("UIAppFonts", []):
            require(ipa.getinfo(PREFIX + resource).file_size > 0, f"Missing {resource}")
        executable = ipa.getinfo(PREFIX + "Luma")
        require((executable.external_attr >> 16) & stat.S_IXUSR, "Missing execute bit")
        verify_binary(ipa.read(executable))
        print(f"Verified {path.name} · {APP_ID} · build {info['CFBundleVersion']} · iOS arm64 · {len(names)} files")


def pack(app, path):
    require(app.name == "Luma.app" and not (app / "_CodeSignature").exists(), "Use the unsigned Luma build")
    path.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=path.parent) as temp:
        candidate = Path(temp) / path.name
        with zipfile.ZipFile(candidate, "w", compression=zipfile.ZIP_DEFLATED) as ipa:
            for source in sorted(app.rglob("*")):
                relative = source.relative_to(app)
                if relative.parts[0] in OMIT or source.is_dir():
                    continue
                require(not source.is_symlink(), f"Unexpected symlink {relative}")
                target = PREFIX + relative.as_posix()
                if relative.as_posix() == "Info.plist":
                    info = plistlib.loads(source.read_bytes())
                    info.pop("NSSupportsLiveActivities", None)
                    info.pop("UIBackgroundModes", None)
                    ipa.writestr(target, plistlib.dumps(info, fmt=plistlib.FMT_BINARY))
                else:
                    ipa.write(source, target)
        verify(candidate)
        os.replace(candidate, path)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    commands = parser.add_subparsers(dest="action", required=True)
    build = commands.add_parser("pack")
    build.add_argument("app", type=Path)
    build.add_argument("ipa", type=Path)
    commands.add_parser("verify").add_argument("ipa", type=Path)
    args = parser.parse_args()
    if args.action == "pack":
        pack(args.app, args.ipa)
    else:
        verify(args.ipa)
