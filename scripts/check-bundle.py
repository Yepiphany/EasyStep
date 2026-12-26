"""Inspect the built bundle locally. Output never includes configuration values."""
from pathlib import Path
import json
import plistlib
import sys

if len(sys.argv) != 3 or sys.argv[2] not in {"personal", "offline"}:
    raise SystemExit("Usage: python3 scripts/check-bundle.py PATH_TO_APP personal|offline")
root = Path(sys.argv[1])
meta = plistlib.loads((root / "Info.plist").read_bytes())
assert meta["CFBundleIdentifier"] == "org.easystep.selfpractice"
for purpose in ("Camera", "Microphone", "Motion"):
    assert meta["NS" + purpose + "UsageDescription"]
assert "NSSpeechRecognitionUsageDescription" not in meta
assert not (root / "Frameworks" / "whisper.framework").exists()
assert not list(root.glob("ggml-*.bin"))
assert (root / "Assets.car").stat().st_size
assert (root / "IntentPrompt.txt").stat().st_size
lines = json.loads((root / "lines.json").read_text(encoding="utf-8"))
assert len(lines) == 45 and len(set(lines.values())) == len(lines)
for clip in lines.values():
    assert (root / (clip + ".m4a")).stat().st_size
data = (root / ".env").read_bytes()
if sys.argv[2] == "offline":
    assert not data
else:
    assert b"API_KEY=" not in data and b"sk-" not in data
    if data.startswith(b"QWEN_DEVELOPMENT_FILE="):
        assert len(data.splitlines()) == 1 and data.rstrip().endswith(b"/.env")
    else:
        credential = json.loads(data)
        assert set(credential) == {"token", "expires_at"} and credential["token"].startswith("st-")
print("Bundle OK:", sys.argv[2], f"configuration, 3 purpose strings, assets, prompt, {len(lines)} clips.")
