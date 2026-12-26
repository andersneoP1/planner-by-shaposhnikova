"""Static checks only. Run at repository root with Python 3.10+."""
import hashlib
import json
import plistlib
import re
import struct
import xml.etree.ElementTree as ET
from pathlib import Path

root = Path(__file__).resolve().parents[1]
src = [p for d in ["Planner", "Sources", "Widgets", "Shared", "Tests", "UITests"]
       for p in (root / d).rglob("*.swift")]
production = "\n".join(p.read_text(encoding="utf-8") for p in src if "Tests" not in p.parts and "UITests" not in p.parts)
assert not re.search(r"\b(TODO|FIXME|fatalError|preconditionFailure|try!|as!)", production)
assert not re.search(r"(?:\w|\]|\))!(?:\.|\s|$)", production)
assert "WKWebView" not in production
catalogs = {}
for path in (root / "Resources").glob("*.xcstrings"):
    catalog = json.loads(path.read_text(encoding="utf-8"))
    catalogs[path.stem] = catalog["strings"]
    for key, entry in catalog["strings"].items():
        for locale in ("en", "ru"):
            value = entry["localizations"][locale]
            if "variations" in value:
                forms = value["variations"]["plural"]
                assert all("%lld" in x["stringUnit"]["value"] for x in forms.values())
                assert {"one", "other"}.issubset(forms)
            else:
                assert value["stringUnit"]["value"].strip(), key
                if path.stem == "AppShortcuts":
                    assert "${applicationName}" in value["stringUnit"]["value"], key
keys = set(re.findall(r'(?:\blocalized|SectionHeader|OptionalDate\(key: |EmptyStateView\(key: |StatisticCard\(key: )\(?\s*"([^"\\]+)"', production))
keys -= {"all.", "widget.", "alert."}
keys.update("all." + x for x in "task habit goal event journal note".split())
keys.update("widget." + x for x in "tasks next progress habits calendar goals summary".split())
keys.update("alert." + x for x in "task habit goal morning evening focus".split())
keys.update("mood." + str(i) for i in range(1, 6))
keys.update("intro." + str(i) for i in range(4))
keys.update("introTitle." + str(i) for i in range(1, 4))
keys.update(re.findall(r'(?:LocalizedStringResource \{ |shortTitle: |@Parameter\(title: )"([^"]+)"', production))
for name in "Page Kind Priority TaskList SortOrder Frequency Appearance GlassLevel PlotStyle HomeSection AlertType Phase Language Export Period CalendarMode".split():
    match = re.search(r"enum " + name + r": String[^{]*\{\s*case ([^\n}]+)", production)
    assert match, name
    keys.update(x.strip() for x in match.group(1).split(","))
missing = keys.difference(catalogs["Localizable"])
assert not missing, sorted(missing)
for p in (root / "Config").glob("*"):
    if p.suffix in [".plist", ".xcprivacy", ".entitlements"]:
        data = plistlib.loads(p.read_bytes())
        if p.name == "Info.plist":
            for key in [k for k in data if k.endswith("UsageDescription")]:
                assert key in catalogs["InfoPlist"]
        if p.suffix == ".xcprivacy":
            assert not data["NSPrivacyTracking"]
for font in plistlib.loads((root / "Config/Info.plist").read_bytes())["UIAppFonts"]:
    assert (root / "Resources" / font).read_bytes()[:4] == b"\x00\x01\x00\x00", font
# Every named location has one illustration, including each of the six editors.
theme = (root / "Planner/DesignSystem/Theme.swift").read_text(encoding="utf-8")
art = theme.split("enum Illustration:", 1)[1].split("static func editor", 1)[0]
locations = re.findall(r'case (\w+) = "(\w+)"', art)
assert len(locations) == len(set(name for _, name in locations)) == 20
illustrations = set()
for location, motif in locations:
    assert len(re.findall(r"\." + location + r"\b", production)) == 1, location
    folder = root / f"Resources/Assets.xcassets/{motif}.imageset"
    asset = json.loads((folder / "Contents.json").read_text())["images"][0]
    data = (folder / asset["filename"]).read_bytes()
    assert data[25] == 6, motif
    digest = hashlib.sha256(data).digest()
    assert digest not in illustrations, f"Repeated illustration {motif}"
    illustrations.add(digest)
    if location == "dayBloom":
        poster = struct.unpack(">II", data[16:24])
        frames = root / "Resources/Assets.xcassets/PeonyBloom.imageset"
        atlas = json.loads((frames / "Contents.json").read_text())["images"][0]
        png = (frames / atlas["filename"]).read_bytes()
        assert poster[0] == poster[1] and png[25] == 6
        assert struct.unpack(">II", png[16:24]) == (poster[0] * 8, poster[1] * 8)
images = 0
for asset in (root / "Resources/Assets.xcassets").glob("*.appiconset/Contents.json"):
    image = json.loads(asset.read_text())["images"][0]
    png = (asset.parent / image["filename"]).read_bytes()
    assert png[:8] == b"\x89PNG\r\n\x1a\n"
    assert struct.unpack(">II", png[16:24]) == (1024, 1024)
    assert png[25] == 2, "App icon must be opaque RGB"
    images += 1
assert images == 3
project = root / "Luma.xcodeproj"
pbx = (project / "project.pbxproj").read_text(encoding="utf-8")
assert "/tmp/" not in pbx and "WIDGET_EXTENSION" in pbx
assert "LumaWidgets.appex in Embed" in pbx
for p in src:
    expected = 2 if "Shared" in p.parts else 1
    assert pbx.count("/* " + p.name + " in Sources */ = ") == expected, str(p)
scheme = ET.parse(project / "xcshareddata/xcschemes/Luma.xcscheme")
assert len(scheme.findall(".//TestableReference")) == 2
assert "IPHONEOS_DEPLOYMENT_TARGET = 26.0" in pbx
print(f"Verified {len(src)} Swift file memberships, {len(catalogs['Localizable'])} localized messages, "
      f"{len(illustrations)} unique illustrations, {images} icons, scheme, plists and manifest.")
