#!/bin/bash
# Runs the interface tests in a simulator and leaves the pictures in build/screens.
# ONLY="testTasks testLinks" runs just these, DEVICE="iPad mini (A17 Pro)" and IOS=18 choose another
# simulator. Without them it is an iPhone 13 with the newest iOS there is. An exact version such as
# IOS=18.0 is downloaded when it is missing. FAST=true builds with the optimizer, as in a release.
# STACK=0x100000 gives the main thread as little room as an iPhone does when the app asks for nothing.
set -o pipefail
cd "$(dirname "$0")/.."
mkdir -p build
[ -d ProjectA.xcodeproj ] || xcodegen --quiet
if [[ "$IOS" == *.* ]] && ! xcrun simctl list runtimes | grep -q "iOS $IOS "; then
  echo "Downloading iOS $IOS"
  xcodebuild -downloadPlatform iOS -buildVersion "$IOS" | tail -2
fi
runtime=$(xcrun simctl list runtimes -j | python3 -c "
import json, os, sys
all = [r for r in json.load(sys.stdin)['runtimes'] if r['isAvailable'] and r['platform'] == 'iOS']
print('iOS:', ', '.join(r['version'] for r in all), file=sys.stderr)
print([r for r in all if r['version'].startswith(os.environ.get('IOS') or '')][-1]['identifier'])") || exit 1
id=$(xcrun simctl create Screens "${DEVICE:-iPhone 13}" "$runtime")
echo "Simulator: ${DEVICE:-iPhone 13}, $runtime"
# It starts while the app is being built.
xcrun simctl boot "$id" &
only=()
for t in $ONLY; do only+=("-only-testing:Screens/ScreensTests/$t"); done
rm -rf build/screens.xcresult build/screens /tmp/projecta-trace.txt
# Plays the part of the Windows program in testSync.
python3 tools/fake_pc.py > build/fake_pc.log 2>&1 &
pc=$!
rm -rf build/load build/stop
started=$(date +%s)
python3 tools/watch_load.py build/load build/stop &
trap "touch build/stop; kill $pc" EXIT
fast=()
if [ "$FAST" = true ]; then fast=(SWIFT_OPTIMIZATION_LEVEL=-O SWIFT_COMPILATION_MODE=wholemodule ENABLE_TESTABILITY=NO); fi
if [ -n "$STACK" ]; then fast+=("MAIN_STACK=$STACK"); fi
xcodebuild test -quiet -project ProjectA.xcodeproj -scheme Screens -destination "id=$id" -derivedDataPath build/sim \
  -resultBundlePath build/screens.xcresult CODE_SIGN_IDENTITY=- CODE_SIGNING_REQUIRED=NO COMPILER_INDEX_STORE_ENABLE=NO "${fast[@]}" "${only[@]}"
code=$?
xcrun xcresulttool get test-results summary --path build/screens.xcresult | python3 -c "
import json, sys
r = json.load(sys.stdin)
print('Passed:', r.get('passedTests'), ' failed:', r.get('failedTests'), ' skipped:', r.get('skippedTests'))
for f in r.get('testFailures', []): print('FAILED', f.get('testName'), '-', f.get('failureText'))"
xcrun xcresulttool export attachments --path build/screens.xcresult --output-path build/raw
python3 - <<'PY'
import json, os, re, shutil, subprocess
os.makedirs('build/screens', exist_ok=True)
for test in json.load(open('build/raw/manifest.json')):
    for a in test['attachments']:
        name = re.sub(r'_\d+_[0-9A-F-]{36}', '', a['suggestedHumanReadableName'])
        base = os.path.splitext(name)[0]
        source = os.path.join('build/raw', a['exportedFileName'])
        group = re.sub(r'.*test(\w+).*', r'\1', test.get('testIdentifier', ''))
        if base.startswith('tree-'): shutil.copy(source, f'build/screens/{group}-{base}.txt')
        if not re.match(r'(ru|en|li)-\d\d-', base): continue
        subprocess.run(['sips', '-s', 'format', 'jpeg', '-s', 'formatOptions', '80', '-Z', '1266', source, '--out', f'build/screens/{group}-{base}.jpg'], stdout=subprocess.DEVNULL)
PY
rm -rf build/raw
touch build/stop
cp build/load/* build/screens/ 2>/dev/null
# Reports of crashes: the reason and the thread that failed.
sleep 5
for f in ~/Library/Logs/DiagnosticReports/ProjectA*.ips; do
  [ -f "$f" ] && [ "$(stat -f %m "$f")" -ge "$started" ] || continue
  cp "$f" build/screens/
  python3 tools/crash.py "$f"
done
if [ -f /tmp/projecta-trace.txt ]; then
  cp /tmp/projecta-trace.txt build/screens/trace.txt
  python3 tools/stalls.py build/screens/trace.txt
fi
ls build/screens | wc -l
exit $code
