#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
target=${1:-mac}
service=${2:-local}
case "$target" in mac|sim|device) ;; *) echo "usage: ./run.sh mac|sim|device local|tongji"; exit 2;; esac
case "$service" in local|tongji) ;; *) exit 2;; esac
export PYTHONDONTWRITEBYTECODE=1
temp=$(mktemp -d "${TMPDIR:-/tmp}/easystep.XXXXXXXX")
dd=${P5_DD:-$temp/dd}
pid=""
booted=0
sim=${P5_SIM:-iPhone 17}
cleanup() {
    if [[ -n "$pid" ]]; then kill "$pid" 2>/dev/null || true; wait "$pid" 2>/dev/null || true; fi
    if [[ "$booted" = 1 ]]; then xcrun simctl shutdown "$sim" || true; fi
    rm -rf "$temp"
}
trap cleanup EXIT
if [[ "$target" != device && "$service" == tongji ]]; then
    python3 tongji.py | tee evidence/tongji-probe.json
fi
if [[ "$target" == mac ]]; then
    swiftc -module-cache-path "$temp/cache" Lab/Core.swift Lab/Media.swift MacRunner.swift -o "$temp/run"
else
    os="iOS"
    if [[ "$target" == sim ]]; then os="iOS Simulator"; fi
    xcodebuild -quiet -project EasyStepLab.xcodeproj -scheme EasyStepLab -configuration Debug \
      -destination "generic/platform=$os" -derivedDataPath "$dd" CODE_SIGNING_ALLOWED=NO \
      COMPILER_INDEX_STORE_ENABLE=NO SWIFT_ENABLE_EXPLICIT_MODULES=NO DEBUG_INFORMATION_FORMAT=dwarf build
    if [[ "$target" == device ]]; then echo 'Unsigned iOS build OK'; exit; fi
    if xcrun simctl boot "$sim" 2>"$temp/boot.log"; then booted=1; fi
    xcrun simctl bootstatus "$sim"
fi
if [[ "$service" == tongji ]]; then
    python3 model.py --tongji >"$temp/net.log" &
else
    python3 model.py >"$temp/net.log" &
fi
pid=$!
sleep .5
kill -0 "$pid"
if [[ "$target" == mac ]]; then
    "$temp/run" "$temp/p5.json"
else
    bundle=org.easystep.traininglab.p5ios
    xcrun simctl install "$sim" "$dd/Build/Products/Debug-iphonesimulator/EasyStepLab.app"
    data=$(xcrun simctl get_app_container "$sim" "$bundle" data)
    file="$data/Documents/p5.json"
    if [[ -f "$file" ]]; then mv "$file" "$temp/previous.json"; fi
    xcrun simctl launch --terminate-running-process "$sim" "$bundle" --probe
    for i in {1..125}; do
        if [[ -s "$file" ]]; then break; fi
        if [[ $(df -k . | awk 'END {print $4}') -lt 420000 ]]; then echo "Low space";exit 1;fi
        sleep 1
    done
    cp "$file" "$temp/p5.json"
fi
tail -1 "$temp/net.log"
mkdir -p evidence
python3 - "$temp/p5.json" "evidence/$target-$service.json" "$service" <<'PY'
import sys,json
from pathlib import Path
j=json.loads(Path(sys.argv[1]).read_text())
j['service']=sys.argv[3]
for key in ('raw','guarded'):
    print(key,sum(c['expected']==c[key] for c in j['cases']),len(j['cases']))
print('checks:',j['checks'])
print('timeoutMs:',j['timeoutMs'],'speech:',j['speech'])
if all(c['raw'] in ('service_error','offline','timeout') for c in j['cases']):sys.exit('No successful request')
Path(sys.argv[2]).write_text(json.dumps(j,indent=2,ensure_ascii=False)+'\n')
if not all(j['checks'].values()):sys.exit('Check failed')
PY
