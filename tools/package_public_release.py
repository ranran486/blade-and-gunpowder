"""Build an auditable source snapshot separately from licensed APK inputs.

No credentials, Git history, caches, or local First Cut pixels enter source ZIPs.
The licensed-runtime mode is a local APK build input, never a source release.
"""
import argparse
import hashlib
import json
from pathlib import Path, PurePosixPath
import re
import shutil
import subprocess
import zipfile

ORIGINAL_IDS = ("orig_cyber", "orig_western", "orig_ronin", "orig_wasteland", "orig_gothic")
MANIFEST = "public-source-manifest.json"
ROOT_FILES = {"project.godot", "export_presets.cfg", "LICENSE", "README.md", "THIRD_PARTY_NOTICES.md", ".gitignore", ".gitattributes", ".editorconfig"}
CODE_DIRS = {"arena", "core", "fighter", "network", "scenes", "ui"}
CODE_SUFFIXES = {".gd", ".uid", ".tscn", ".tres", ".gdshader", ".gdshaderinc", ".json"}
TOOLS = {"tools/build_android.ps1", "tools/check_source.ps1", "tools/package_public_release.py", "tools/test_public_release.py", "tools/build_combat_audio.py"}
TESTS = {"test_combat", "test_rounds", "test_gesture", "test_footwork", "test_command_gate", "test_platform_targets", "test_public_release"}
IGNORED = {".git", ".godot", "builds", "exports", "__pycache__"}
SECRET = re.compile(rb"(?:gh[pousr]_[A-Za-z0-9]{30,}|github_pat_[A-Za-z0-9_]{30,}|-----BEGIN (?:RSA |EC |OPENSSH )?PRIVATE KEY-----)")
PERSONAL_PATH = re.compile(rb"[A-Za-z]:[\\/](?:Users|GameDev|xz)[\\/]", re.I)


def relative_path(name):
    path = PurePosixPath(name)
    if "\\" in name or ":" in name or path.is_absolute() or ".." in path.parts:
        raise ValueError("Unsafe relative path: " + name)
    return path


def source_allowed(name):
    path = relative_path(name)
    if name in ROOT_FILES or name in TOOLS or name in {"docs/public-build.md", "third_party/ASSET_LICENSES.md"}:
        return True
    if path.parts[0] in CODE_DIRS:
        return path.suffix in CODE_SUFFIXES
    if name.startswith("addons/gut/"):
        return path.suffix in CODE_SUFFIXES | {".cfg", ".md", ".txt", ".svg", ".png", ".import", ".ttf", ".otf"}
    if name.startswith("third_party/godot/"):
        return path.suffix in {".txt", ".json"}
    if name.startswith("third_party/"):
        return path.name.startswith("LICENSE") and path.suffix in {".md", ".txt", ""}
    if path.parts[0] == "tests":
        return path.stem in TESTS or (path.suffix == ".uid" and path.name.removesuffix(".gd.uid") in TESTS)
    if name.startswith(("assets/upstream/", "assets/ui/symbols/", "assets/audio/")):
        return path.suffix in {".png", ".webp", ".svg", ".wav", ".ogg", ".import", ".md"}
    return name in {"assets/art/cosmetic_concepts.png", "assets/art/cosmetic_concepts.png.import", "assets/art/README.md"}


def set_value(text, section, key, value):
    lines = text.splitlines()
    start = next((i for i, line in enumerate(lines) if line.strip() == "[" + section + "]"), None)
    assignment = key + "=" + value
    if start is None:
        lines.extend(["", "[" + section + "]", assignment])
    else:
        end = next((i for i in range(start + 1, len(lines)) if lines[i].startswith("[")), len(lines))
        existing = next((i for i in range(start + 1, end) if lines[i].split("=", 1)[0].strip() == key), None)
        if existing is None:
            lines.insert(end, assignment)
        else:
            lines[existing] = assignment
    return "\n".join(lines).rstrip() + "\n"


def public_bytes(name, data):
    if PurePosixPath(name).suffix in CODE_SUFFIXES | {".md", ".ps1", ".py", ".cfg", ".godot", ".txt", ".import", ".svg"} or name in ROOT_FILES:
        data = data.decode("utf-8").replace("\r\n","\n").replace("\r","\n").encode("utf-8")
    if name == ".gitattributes":
        return data.replace(b"eol=crlf",b"eol=lf")
    if name == "project.godot":
        text = data.decode("utf-8")
        for section, key, value in [
            ("distribution", "original_costumes_only", "true"),
            ("editor_plugins", "enabled", "PackedStringArray()"),
            ("application", "config/name", '"刃与硝烟 · 开源版"'),
            ("application", "config/use_custom_user_dir", "true"),
            ("application", "config/custom_user_dir_name", '"blade-and-gunpowder-public"'),
        ]:
            text = set_value(text, section, key, value)
        return text.encode("utf-8")
    if name == "export_presets.cfg":
        text = data.decode("utf-8")
        text = set_value(text, "preset.0.options", "package/unique_name", '"org.bladeandgunpowder.public"')
        text = set_value(text, "preset.0.options", "package/name", '"刃与硝烟 · 开源版"')
        return text.encode("utf-8")
    if name == "tools/build_android.ps1":
        text = data.decode("utf-8")
        text = re.sub(r"\[string\]\$GodotPath\s*=\s*'[^']+'", "[string]$GodotPath = 'godot'", text)
        text = re.sub(r"\[string\]\$JavaHome\s*=\s*'[^']+'", "[string]$JavaHome = $env:JAVA_HOME", text)
        return text.encode("utf-8")
    if name == ".gitignore":
        return data.rstrip() + b"\n.superpowers/\n"
    return data


def audit(name, data):
    if SECRET.search(data):
        raise ValueError("Possible secret in " + name)
    if PurePosixPath(name).suffix in CODE_SUFFIXES | {".md", ".ps1", ".py", ".cfg", ".godot", ".txt"} and PERSONAL_PATH.search(data):
        raise ValueError("Machine-specific private path in " + name)


def write_manifest(target):
    files = {}
    for path in sorted(target.rglob("*")):
        if not path.is_file():
            continue
        name = path.relative_to(target).as_posix()
        if name == MANIFEST or any(part in IGNORED for part in PurePosixPath(name).parts):
            continue
        if not source_allowed(name):
            raise ValueError("Unexpected source payload: " + name)
        data = path.read_bytes()
        audit(name, data)
        files[name] = {"size": len(data), "sha256": hashlib.sha256(data).hexdigest()}
    payload = {"format": 1, "kind": "mit-source-without-first-cut-pixels", "costumes": ["current"] + list(ORIGINAL_IDS), "files": files}
    (target / MANIFEST).write_text(json.dumps(payload, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    return payload


def stage_source(root, target, files):
    root, target = Path(root).resolve(), Path(target).resolve()
    if root == target or root.is_relative_to(target):
        raise ValueError("Output cannot contain or replace the original repository")
    if target.exists() and any(target.iterdir()):
        raise ValueError("Output must be a new or empty directory")
    selected = {}
    for name in sorted(set(files)):
        relative_path(name)
        if not source_allowed(name):
            continue
        path = root / name
        if path.is_symlink() or not path.resolve().is_relative_to(root):
            raise ValueError("Source symlink/escape: " + name)
        if not path.is_file():
            raise ValueError("Source file missing: " + name)
        data = public_bytes(name, path.read_bytes())
        audit(name, data)
        selected[name] = data
    for required in ("project.godot", "export_presets.cfg", "LICENSE", "README.md", "THIRD_PARTY_NOTICES.md"):
        if required not in selected:
            raise ValueError("Required source file absent: " + required)
    target.mkdir(parents=True, exist_ok=True)
    for name, data in selected.items():
        destination = target / name
        destination.parent.mkdir(parents=True, exist_ok=True)
        destination.write_bytes(data)
    return write_manifest(target)


def verify_snapshot(target):
    target = Path(target)
    manifest = json.loads((target / MANIFEST).read_text(encoding="utf-8"))
    if manifest.get("format") != 1 or manifest.get("kind") != "mit-source-without-first-cut-pixels":
        raise ValueError("Invalid source manifest")
    actual = set()
    for path in target.rglob("*"):
        name = path.relative_to(target).as_posix()
        if any(part in IGNORED for part in PurePosixPath(name).parts) or name == MANIFEST:
            continue
        if path.is_symlink():
            raise ValueError("Snapshot contains a symlink: " + name)
        if not path.is_file():
            continue
        actual.add(name)
        record = manifest["files"].get(name)
        data = path.read_bytes()
        if not source_allowed(name) or record != {"size": len(data), "sha256": hashlib.sha256(data).hexdigest()}:
            raise ValueError("Source payload differs from manifest: " + name)
        audit(name, data)
    if actual != set(manifest["files"]):
        raise ValueError("Missing or extra source payload")
    return len(actual)


def archive_snapshot(target, output):
    verify_snapshot(target)
    target, output = Path(target), Path(output)
    manifest = json.loads((target / MANIFEST).read_text(encoding="utf-8"))
    output.parent.mkdir(parents=True, exist_ok=True)
    with zipfile.ZipFile(output, "w", zipfile.ZIP_DEFLATED) as archive:
        for name in sorted(list(manifest["files"]) + [MANIFEST]):
            archive.write(target / name, name)
    return verify_archive(output)


def verify_archive(path):
    with zipfile.ZipFile(path) as archive:
        if archive.testzip() is not None or len(archive.namelist()) != len(set(archive.namelist())):
            raise ValueError("ZIP corruption or duplicate entries")
        manifest = json.loads(archive.read(MANIFEST))
        if set(archive.namelist()) != set(manifest["files"]) | {MANIFEST}:
            raise ValueError("ZIP missing/extra payload")
        for name, record in manifest["files"].items():
            relative_path(name)
            data = archive.read(name)
            if not source_allowed(name) or record != {"size": len(data), "sha256": hashlib.sha256(data).hexdigest()}:
                raise ValueError("Invalid ZIP payload: " + name)
            audit(name, data)
        return len(manifest["files"])


def add_licensed_runtime(root, target):
    """Local build input only; source verification intentionally rejects it."""
    root, target = Path(root).resolve(), Path(target).resolve()
    base = root / "assets/local_first_cut"
    catalog = json.loads((base / "wardrobe/catalog.json").read_text(encoding="utf-8"))
    selected = {ident: catalog["looks"][ident] for ident in ORIGINAL_IDS}
    destination = target / "assets/local_first_cut"
    if destination.exists():
        raise ValueError("Licensed runtime destination already exists")
    for path in sorted(base.iterdir()):
        if not path.is_file() or path.name in {"catalog.json", "contact.png", "contact.png.import"} or path.name.startswith(("arm_", "torso_")):
            continue
        if path.suffix not in {".png", ".json", ".ogg", ".wav", ".import"}:
            continue
        if path.is_symlink():
            raise ValueError("Licensed symlink: " + path.name)
        destination.mkdir(parents=True, exist_ok=True)
        shutil.copy2(path, destination / path.name)
    for ident in ORIGINAL_IDS:
        for path in sorted((base / "wardrobe" / ident).rglob("*")):
            if not path.is_file():
                continue
            if path.is_symlink() or not path.resolve().is_relative_to(base.resolve()):
                raise ValueError("Licensed resource escape")
            if path.suffix not in {".png", ".json", ".import"}:
                continue
            relative = path.relative_to(base)
            output = destination / relative
            output.parent.mkdir(parents=True, exist_ok=True)
            shutil.copy2(path, output)
    catalog["looks"] = selected
    (destination / "wardrobe").mkdir(parents=True, exist_ok=True)
    (destination / "wardrobe/catalog.json").write_text(json.dumps(catalog, ensure_ascii=False, separators=(",", ":")), encoding="utf-8")
    return sum(1 for path in destination.rglob("*") if path.is_file())


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--root", type=Path, default=Path(__file__).resolve().parents[1])
    parser.add_argument("--stage", type=Path)
    parser.add_argument("--archive", type=Path)
    parser.add_argument("--verify", type=Path)
    parser.add_argument("--licensed-apk-inputs", action="store_true")
    args = parser.parse_args()
    if args.verify:
        count = verify_archive(args.verify) if args.verify.suffix == ".zip" else verify_snapshot(args.verify)
        print("PUBLIC_SOURCE_VERIFIED", count)
        return
    if not args.stage:
        parser.error("--stage is required")
    result = subprocess.run(["git", "ls-files", "--cached", "--others", "--exclude-standard", "-z"], cwd=args.root, check=True, capture_output=True)
    files = [name for name in result.stdout.decode("utf-8").split("\0") if name]
    manifest = stage_source(args.root, args.stage, files)
    if args.archive:
        archive_snapshot(args.stage, args.archive)
    if args.licensed_apk_inputs:
        print("LICENSED_APK_INPUTS", add_licensed_runtime(args.root, args.stage))
    print("PUBLIC_SOURCE_STAGED", len(manifest["files"]), args.stage)


if __name__ == "__main__":
    main()
