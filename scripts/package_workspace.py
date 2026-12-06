"""Package reproducible sources and the synthetic debug milestone (no old runs)."""
from pathlib import Path
import hashlib
import json
import zipfile

root = Path(__file__).resolve().parents[1]
digest = lambda data: hashlib.sha256(data).hexdigest()
outputs = [root / "build" / ("voicelab_debug." + ext) for ext in ("bit", "xsa", "elf")]
with zipfile.ZipFile(outputs[1]) as xsa:
    bit_members = [name for name in xsa.namelist() if name.endswith(".bit")]
    assert len(bit_members) == 1, bit_members
    assert digest(xsa.read(bit_members[0])) == digest(outputs[0].read_bytes()), "XSA/bit mismatch"
platform_xsa = root / "vitis_workspace/voicelab_platform/hw/voicelab_debug.xsa"
assert digest(platform_xsa.read_bytes()) == digest(outputs[1].read_bytes()), "BSP platform/XSA mismatch"
for source in (root / "firmware").iterdir():
    if source.suffix in (".c", ".h"):
        imported = root / "vitis_workspace/voicelab_app/src" / source.name
        assert imported.read_bytes() == source.read_bytes(), f"Stale Vitis source: {source.name}"

selected = [root / "README.md", root / "AGENTS.md", root / ".gitignore"]
for directory in ("rtl", "firmware", "constraints", "scripts", "tests"):
    selected += [p for p in (root / directory).rglob("*") if p.is_file()]
selected += list((root / "docs").glob("*.md"))
selected += [p for p in (root / "reference/385_lab7_2/ip_repo").rglob("*") if p.is_file()]
selected += [root / "reference/385_lab7_2/lab7_2_block.srcs/sources_1/bd/mb_graphics/mb_graphics.bd"]
selected += outputs
for pattern in ("debug_*.rpt", "graphics_preview.png", "*vitis.log", "final_build.log", "audit_build.log", "firmware_*.txt", "firmware_test.log", "xparameters.h"):
    selected += list((root / "build").glob(pattern))
selected += list((root / "build/tests").glob("tb_*.log"))
selected = sorted(set(selected))
manifest = {
    "milestone": "arnav-synthetic-control-graphics-debug",
    "live_audio_verified": False,
    "tool_version": "Vivado/Vitis 2022.2",
    "sha256": {str(p.relative_to(root)).replace("\\", "/"): digest(p.read_bytes()) for p in selected},
}
manifest_path = root / "build/manifest.json"
manifest_path.write_text(json.dumps(manifest, indent=2) + "\n", encoding="utf-8")
selected.append(manifest_path)
archive = root.parent / "VoiceLab_Arnav_Source_and_Debug.zip"
with zipfile.ZipFile(archive, "w", zipfile.ZIP_DEFLATED) as bundle:
    for source in selected:
        bundle.write(source, "VoiceLab_Arnav/" + str(source.relative_to(root)).replace("\\", "/"))
print("PASS: embedded bitstream, final platform XSA and imported firmware sources match")
print(f"Packaged {len(selected)} files: {archive} ({archive.stat().st_size} bytes)")
