#!/usr/bin/env python3
"""Validate the generated Xcode project without Xcode."""

from __future__ import annotations

import json
import re
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
PBX = ROOT / "PWROutlet.xcodeproj" / "project.pbxproj"
SCHEME = ROOT / "PWROutlet.xcodeproj" / "xcshareddata" / "xcschemes" / "PWROutlet.xcscheme"
ID_RE = re.compile(r"\b[0-9A-F]{24}\b")


def fail(message: str) -> None:
    print(f"validate_project: {message}", file=sys.stderr)
    raise SystemExit(1)


class Parser:
    def __init__(self, text: str) -> None:
        self.text = text
        self.i = 0

    def parse(self):
        self.skip()
        value = self.value()
        self.skip()
        if self.i != len(self.text):
            fail(f"trailing pbxproj text at offset {self.i}")
        return value

    def skip(self) -> None:
        while self.i < len(self.text):
            if self.text[self.i].isspace():
                self.i += 1
                continue
            if self.text.startswith("//", self.i):
                end = self.text.find("\n", self.i)
                self.i = len(self.text) if end < 0 else end + 1
                continue
            if self.text.startswith("/*", self.i):
                end = self.text.find("*/", self.i + 2)
                if end < 0:
                    fail("unterminated comment")
                self.i = end + 2
                continue
            break

    def value(self):
        self.skip()
        if self.i >= len(self.text):
            fail("unexpected end of pbxproj")
        char = self.text[self.i]
        if char == "{":
            return self.dict()
        if char == "(":
            return self.array()
        if char == '"':
            return self.quoted()
        return self.bare()

    def dict(self):
        self.i += 1
        result = {}
        while True:
            self.skip()
            if self.text[self.i] == "}":
                self.i += 1
                return result
            key = self.value()
            self.skip()
            if self.text[self.i] != "=":
                fail(f"expected = after key {key}")
            self.i += 1
            result[key] = self.value()
            self.skip()
            if self.text[self.i] == ";":
                self.i += 1

    def array(self):
        self.i += 1
        result = []
        while True:
            self.skip()
            if self.text[self.i] == ")":
                self.i += 1
                return result
            result.append(self.value())
            self.skip()
            if self.text[self.i] == ",":
                self.i += 1

    def quoted(self) -> str:
        self.i += 1
        chars = []
        while self.i < len(self.text):
            char = self.text[self.i]
            self.i += 1
            if char == "\\":
                chars.append(self.text[self.i])
                self.i += 1
                continue
            if char == '"':
                return "".join(chars)
            chars.append(char)
        fail("unterminated string")
        return ""

    def bare(self) -> str:
        start = self.i
        while self.i < len(self.text) and self.text[self.i] not in " \t\r\n;=(){},":
            self.i += 1
        if start == self.i:
            fail(f"unexpected character {self.text[self.i]!r} at {self.i}")
        return self.text[start:self.i]


def main() -> None:
    if not PBX.is_file():
        fail(f"missing {PBX}")
    lint = subprocess.run(["plutil", "-lint", "--", str(PBX)], capture_output=True, text=True)
    if lint.returncode != 0:
        fail((lint.stdout + lint.stderr).strip() or "plutil -lint failed")

    project = Parser(PBX.read_text(encoding="utf-8")).parse()
    objects = project.get("objects")
    if not isinstance(objects, dict):
        fail("pbxproj has no objects dictionary")

    root = project.get("rootObject")
    if root not in objects:
        fail(f"rootObject {root} is missing")

    defined = set(objects)
    referenced = set(ID_RE.findall(PBX.read_text(encoding="utf-8")))
    missing = sorted(referenced - defined)
    if missing:
        fail("referenced IDs are not defined: " + ", ".join(missing))

    package_desc = subprocess.run(
        ["swift", "package", "describe", "--type", "json"],
        cwd=ROOT,
        capture_output=True,
        text=True,
    )
    if package_desc.returncode != 0:
        fail(package_desc.stderr or "swift package describe failed")
    package = json.loads(package_desc.stdout)
    product_names = {item["name"] for item in package.get("products", [])}
    if "OutletCore" not in product_names:
        fail("Package.swift does not export product OutletCore")

    local_refs = [obj for obj in objects.values() if obj.get("isa") == "XCLocalSwiftPackageReference"]
    if len(local_refs) != 1 or local_refs[0].get("relativePath") != ".":
        fail("expected one XCLocalSwiftPackageReference with relativePath .")

    products = [(key, obj) for key, obj in objects.items() if obj.get("isa") == "XCSwiftPackageProductDependency"]
    if len(products) != 1 or products[0][1].get("productName") != "OutletCore":
        fail("expected XCSwiftPackageProductDependency productName OutletCore")
    package_ids = {key for key, obj in objects.items() if obj.get("isa") == "XCLocalSwiftPackageReference"}
    if products[0][1].get("package") not in package_ids:
        fail("OutletCore product does not point at the local package reference")

    targets = [(key, obj) for key, obj in objects.items() if obj.get("isa") == "PBXNativeTarget"]
    names = sorted(obj.get("name") for _, obj in targets)
    if names != ["PWROutlet", "PWROutletAppTests", "PWROutletUITests"]:
        fail(f"expected targets PWROutlet, PWROutletAppTests, and PWROutletUITests, got {names}")
    target_id, target = next((key, obj) for key, obj in targets if obj.get("name") == "PWROutlet")
    product_dep_ids = {key for key, _ in products}
    deps = target.get("packageProductDependencies") or []
    if set(deps) != product_dep_ids:
        fail("PWROutlet target is not linked to the OutletCore package product")

    source_files = []
    for phase_id in target.get("buildPhases", []):
        phase = objects[phase_id]
        if phase.get("isa") != "PBXSourcesBuildPhase":
            continue
        for build_id in phase.get("files", []):
            file_ref = objects[build_id].get("fileRef")
            source_files.append(objects[file_ref].get("path"))
    if any(path and (path.startswith("Sources/") or path.endswith(".c")) for path in source_files):
        fail("app target still compiles package sources directly: " + ", ".join(source_files))
    if "App/PWROutlet/ReceiptPreviewView.swift" not in source_files:
        fail("app target does not compile ReceiptPreviewView.swift")
    if "App/PWROutlet/FieldTestRootView.swift" not in source_files:
        fail("app target does not compile FieldTestRootView.swift")

    stamp_phases = [
        obj for obj in objects.values()
        if obj.get("isa") == "PBXShellScriptBuildPhase" and "build stamp" in str(obj.get("name", "")).lower()
    ]
    if len(stamp_phases) != 2:
        fail(f"expected two build stamp script phases, got {len(stamp_phases)}")
    phase_ids = target.get("buildPhases") or []
    first_phase = objects.get(phase_ids[0], {}) if phase_ids else {}
    if first_phase.get("name") != "Write build stamp":
        fail("Write build stamp must run before Compile Sources")
    for phase in stamp_phases:
        if "$(DERIVED_FILE_DIR)/OutletCommit.txt" not in (phase.get("outputPaths") or []) and phase.get("name") == "Write build stamp":
            fail("Write build stamp must declare OutletCommit.txt as an output")
        script = str(phase.get("shellScript", ""))
        if "write_build_stamp.sh" not in script:
            fail("build stamp phase does not run scripts/write_build_stamp.sh")

    for obj in objects.values():
        if obj.get("isa") != "PBXShellScriptBuildPhase":
            continue
        outputs = [str(path) for path in (obj.get("outputPaths") or [])]
        if any("INFOPLIST_PATH" in path or path.endswith("Info.plist") for path in outputs):
            fail("a run-script phase outputs INFOPLIST_PATH")

    framework_products = []
    for phase_id in target.get("buildPhases", []):
        phase = objects[phase_id]
        if phase.get("isa") != "PBXFrameworksBuildPhase":
            continue
        for build_id in phase.get("files", []):
            product_ref = objects[build_id].get("productRef")
            if product_ref:
                framework_products.append(objects[product_ref].get("productName"))
    if framework_products != ["OutletCore"]:
        fail(f"Frameworks phase products are {framework_products}, expected ['OutletCore']")

    settings_ok = False
    for obj in objects.values():
        if obj.get("isa") == "XCBuildConfiguration" and obj.get("buildSettings", {}).get("PRODUCT_BUNDLE_IDENTIFIER") == "app.pizzapal.pwroutlet":
            settings_ok = True
    if not settings_ok:
        fail("bundle identifier app.pizzapal.pwroutlet is missing")

    # Every build phase, configuration list, and product reference on the target must exist.
    for phase_id in target.get("buildPhases", []):
        if phase_id not in objects:
            fail(f"missing build phase {phase_id}")
    if target.get("buildConfigurationList") not in objects:
        fail("target configuration list is missing")
    if target.get("productReference") not in objects:
        fail("target product reference is missing")
    project_obj = objects[root]
    if project_obj.get("mainGroup") not in objects:
        fail("mainGroup is missing")
    for package_id in project_obj.get("packageReferences", []):
        if package_id not in objects:
            fail(f"missing package reference {package_id}")

    if not SCHEME.is_file():
        fail("shared scheme PWROutlet.xcscheme is missing")
    scheme_text = SCHEME.read_text(encoding="utf-8")
    if target_id not in scheme_text or "PWROutlet.app" not in scheme_text:
        fail("shared scheme does not reference the PWROutlet target")
    if "PWROutletAppTests.xctest" not in scheme_text:
        fail("shared scheme does not include the Simulator XCTest target")
    if "PWROutletUITests.xctest" not in scheme_text:
        fail("shared scheme does not include the UI test target")

    resources = ROOT / "Sources/OutletCore/Resources"
    for name in ("DejaVuSans-Bold.ttf", "NotoEmoji-Regular.ttf"):
        if not (resources / name).is_file():
            fail(f"OutletCore resource missing: {name}")
    package_text = (ROOT / "Package.swift").read_text(encoding="utf-8")
    if '.process("Resources")' not in package_text:
        fail("Package.swift does not process OutletCore Resources")

    print("validate_project: passed")
    print(f"objects: {len(objects)}")
    print("plutil lint: passed")
    print("package product: OutletCore")
    print("local package path: .")
    print("app sources: " + ", ".join(source_files))


if __name__ == "__main__":
    main()
