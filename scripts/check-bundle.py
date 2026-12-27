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
for language, name in (("zh-Hans", "小栗"), ("zh-Hant", "小栗"), ("en", "EasyStep")):
    strings = root / f"{language}.lproj" / "InfoPlist.strings"
    localized = plistlib.loads(strings.read_bytes())
    assert localized["CFBundleDisplayName"] == localized["CFBundleName"] == name
for purpose in ("Camera", "Microphone", "Motion"):
    assert meta["NS" + purpose + "UsageDescription"]
microphone = meta["NSMicrophoneUsageDescription"]
assert "发给小栗" in microphone and "网络" in microphone
assert "NSSpeechRecognitionUsageDescription" not in meta
assert not (root / "Frameworks" / "whisper.framework").exists()
assert not list(root.glob("ggml-*.bin"))
assert (root / "Assets.car").stat().st_size
prompt = (root / "TutorPrompt.txt").read_text(encoding="utf-8")
assert "你是小栗" in prompt
assert "只有点“说完了”" in microphone and "只有点“说完了”" in prompt
for term in ("千问", "通义", "阿里云", "qwen", "dashscope"):
    assert term not in (microphone + prompt).lower()
assert not (root / "lines.json").exists()
assert not (root / "IntentPrompt.txt").exists()
assert not list(root.rglob("*.m4a"))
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
print("Bundle OK:", sys.argv[2], "configuration, 3 purpose strings, assets, live tutor prompt, no canned audio.")
