"""Verify matching implemented hardware/BSP/firmware and record delivery hashes."""
from pathlib import Path
import hashlib
import json
import re
import shutil
import sys
import zipfile

root = Path(__file__).resolve().parents[1]
out = root / "build/live"
digest = lambda data: hashlib.sha256(data).hexdigest()
bit, xsa, elf = [out / f"voicelab_live.{ext}" for ext in ("bit", "xsa", "elf")]
for artifact in (bit, xsa, elf):
    assert artifact.is_file() and artifact.stat().st_size, f"Missing {artifact}"
with zipfile.ZipFile(xsa) as archive:
    embedded = [n for n in archive.namelist() if n.endswith(".bit")]
    assert len(embedded) == 1
    assert digest(archive.read(embedded[0])) == digest(bit.read_bytes()), "XSA/BIT mismatch"
workspace = Path(sys.argv[1]).resolve() if len(sys.argv) > 1 else root / "vitis_workspace_live"
assert digest((workspace / "voicelab_platform/hw/voicelab_live.xsa").read_bytes()) == digest(xsa.read_bytes()), "BSP/XSA mismatch"
assert (workspace / "voicelab_app/Debug/voicelab_app.elf").read_bytes() == elf.read_bytes(), "ELF mismatch"
for source in (root / "firmware").iterdir():
    if source.suffix in (".c", ".h"):
        assert (workspace / "voicelab_app/src" / source.name).read_bytes() == source.read_bytes(), f"Stale firmware: {source.name}"
test_names = [p.stem for p in sorted((root / "tests").glob("tb_*.sv"))]
test_out = out / "tests"
test_out.mkdir(exist_ok=True)
for name in test_names:
    log = root / "build/tests/current" / f"{name}.log"
    contents = log.read_text(errors="replace")
    assert f"PASS {name}" in contents or f"PASS: {name}" in contents, f"Missing PASS: {name}"
    shutil.copy2(log, test_out / log.name)
# Keep Vivado's padded report columns while removing only terminal whitespace;
# this makes generated reports clean in source control without changing values.
for report in out.glob("*.rpt"):
    data = report.read_bytes()
    cleaned = re.sub(rb"[ \t]+(?=\r?$)", b"", data, flags=re.MULTILINE)
    if cleaned != data:
        report.write_bytes(cleaned)
headers = list((workspace / "voicelab_platform/microblaze_0/standalone_domain/bsp").rglob("xparameters.h"))
assert headers, "Generated BSP xparameters.h missing"
shutil.copy2(headers[0], out / "xparameters.h")
files = [bit, xsa, elf] + sorted(out.glob("*.rpt"))
files += sorted(test_out.glob("*.log")) + [out / "xparameters.h"]
if (out / "firmware_size.txt").exists():
    files.append(out / "firmware_size.txt")
files += [p for folder in ("rtl", "firmware", "constraints", "scripts", "tests")
          for p in sorted((root / folder).rglob("*"))
          if p.is_file() and "__pycache__" not in p.parts]
manifest = {
    "target": "voicelab_live_top", "tool_version": "Vivado/Vitis 2022.2",
    "hardware_acceptance": "Board acceptance pending for the Clean A/B toggle and clip library: verify Clean reset-off, C toggling, persistent HDMI Clean status during replay, fixed-volume Normal/FIR A/B listening, record/stop, overwrite protection, delete and mute behavior. Digital tests do not establish analog noise reduction.",
    "rtl_tests_passed": test_names,
    "sha256": {p.relative_to(root).as_posix(): digest(p.read_bytes()) for p in files},
}
(out / "manifest.json").write_text(json.dumps(manifest, indent=2) + "\n", encoding="utf-8")
print("PASS: live embedded BIT, platform XSA, ELF and imported firmware all match")
