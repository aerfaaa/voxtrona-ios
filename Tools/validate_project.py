"""Check generated project structure without requiring Xcode."""
from pathlib import Path
import json
import plistlib
import re
import xml.etree.ElementTree as ET

root = Path(__file__).resolve().parents[1]
text = (root / "VoxtronaIOS.xcodeproj/project.pbxproj").read_text(encoding="utf-8")
tokens = re.findall(r'"(?:\\.|[^"\\])*"|[{}()=;,]|-?\d+', text.split("\n", 1)[1])
cursor = 0
def pop(expected=None):
    global cursor
    value = tokens[cursor]
    cursor += 1
    if expected is not None and value != expected:
        raise ValueError(f"Expected {expected}, got {value}")
    return value
def parse():
    token = pop()
    if token == "{":
        result = {}
        while tokens[cursor] != "}":
            key = parse()
            pop("=")
            result[key] = parse()
            pop(";")
        pop("}")
        return result
    if token == "(":
        result = []
        while tokens[cursor] != ")":
            result.append(parse())
            if tokens[cursor] == ",": pop(",")
        pop(")")
        return result
    return json.loads(token)
project = parse()
assert cursor == len(tokens)
objects = project["objects"]
assert objects[project["rootObject"]]["isa"] == "PBXProject"
refs = ["fileRef", "target", "targetProxy", "containerPortal", "productReference", "buildConfigurationList",
        "mainGroup", "productRefGroup", "remoteGlobalIDString"]
for obj in objects.values():
    for key in refs:
        if key in obj: assert obj[key] in objects, (key, obj[key])
    if obj["isa"] == "PBXFileReference" and obj.get("sourceTree") == "SOURCE_ROOT":
        assert (root / obj["path"]).exists(), obj["path"]
    for key in ["files", "children", "buildPhases", "dependencies", "buildConfigurations", "targets"]:
        for ref in obj.get(key, []): assert ref in objects, (key, ref)
paths = {o.get("path") for o in objects.values() if o["isa"] == "PBXFileReference"}
for f in (root / "ios/Sources").rglob("*.swift"):
    assert f.relative_to(root).as_posix() in paths, f
for f in [root/"ios/Info.plist", root/"Widget/Info.plist", root/"ios/Auralis.entitlements", root/"Widget/Auralis.entitlements"]:
    plistlib.loads(f.read_bytes())
ET.parse(root / "VoxtronaIOS.xcodeproj/xcshareddata/xcschemes/VoxtronaIOS.xcscheme")
for f in (root / "ios/Resources").rglob("*.json"): json.loads(f.read_text(encoding="utf-8"))
for f in (root / "ios/Resources").rglob("*.png"): assert f.read_bytes().startswith(b"\x89PNG\r\n\x1a\n")
print("Project structure, references, plists, scheme and assets validated.")
