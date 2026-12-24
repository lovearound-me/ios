#!/bin/bash
# Every test on made-up data, iPhone and watch, on a Mac: builds once, then
# runs the tests side by side. Nothing signs in or reaches the server.
#
#   scripts/test.sh             two iPhones and a watch at once
#   PHONES=1 scripts/test.sh    fewer at once, for a busy or smaller Mac
#
# It has simulators of its own, «Love Around tests …», shut down at the end but
# kept: a new one spends minutes setting itself up, and four new ones at once
# brought a 10-core Mac to a crawl. Made one by one, on the first run only.
#
# Logs and .xcresult of a failed part stay in build/tests.
set -uo pipefail
cd "$(dirname "$0")/.."
phones=${PHONES:-2}
out=build/tests
rm -rf "$out" && mkdir -p "$out"

sims=()
cleanup() {
    for s in ${sims[@]+"${sims[@]}"}; do xcrun simctl shutdown "$s"; done >/dev/null 2>&1
}
trap cleanup EXIT
trap 'kill $(jobs -p) 2>/dev/null; exit 130' INT TERM

python3 scripts/check-i18n.py || exit 1
xcodegen generate --quiet || exit 1

# Signed to run locally, not CODE_SIGNING_ALLOWED=NO: without a signature the
# watch widgets have no bundle identifier, and watchOS 27 stops them with
# "Can't create CHSIntentReference" (WatchAnyoneControl).
xcode=(xcodebuild -project LoveAround.xcodeproj -derivedDataPath build CODE_SIGN_IDENTITY=-)
for part in "LoveAroundWatch watchOS" "LoveAround iOS"; do
    read -r scheme os <<<"$part"
    "${xcode[@]}" -scheme "$scheme" -destination "generic/platform=$os Simulator" \
        -quiet build-for-testing >"$out/build-$os.log" 2>&1 || {
        grep -E "error:" "$out/build-$os.log" | sort -u
        echo "the $os build failed: $out/build-$os.log"
        exit 1
    }
done
echo "built in ${SECONDS}s"

# boot <iOS|watchOS> <name>: our simulator, up and without an older app
boot() {
    local sim
    sim=$(scripts/simulator.py "$1" "Love Around tests $2" 2>/dev/null) || {
        echo "no simulator for $1"
        exit 1
    }
    sims+=("$sim")
    xcrun simctl bootstatus "$sim" -b >/dev/null
    xcrun simctl uninstall "$sim" me.lovearound.ios
    xcrun simctl uninstall "$sim" me.lovearound.ios.watchkitapp
}
for ((n = 1; n <= phones; n++)); do boot iOS "$n"; done
boot watchOS watch
echo "simulators up at ${SECONDS}s"

# run <name> <scheme> <simulator> <tests…>
run() {
    local name=$1 scheme=$2 sim=$3 start=$SECONDS
    shift 3
    "${xcode[@]}" -scheme "$scheme" -destination "id=$sim" -collect-test-diagnostics never \
        -resultBundlePath "$out/$name.xcresult" "$@" test-without-building >"$out/$name.log" 2>&1
    local code=$?
    echo "$name: $(grep -cE "^Test Case .* passed" "$out/$name.log") passed, $((SECONDS - start))s"
    grep -E "^Test Case .* failed|error: " "$out/$name.log" | sort -u
    return $code
}

# PhoneDemoUITests is nearly all the time, so its tests are dealt out to the
# iPhones in turn. The first one runs everything that isn't dealt to another:
# a new test or class can't be left out. The live tests need the real server.
demo=LoveAroundUITests/PhoneDemoUITests
pids=()
for ((n = 0; n < phones; n++)); do
    names=$(grep -oE "func test[A-Za-z0-9_]+" PhoneUITests/PhoneDemoUITests.swift |
        awk -v n="$n" -v of="$phones" 'n == 0 ? (NR - 1) % of != 0 : (NR - 1) % of == n {print $2}')
    if [ "$n" = 0 ]; then
        tests=(-only-testing:LoveAroundUITests -skip-testing:LoveAroundUITests/PhoneLiveUITests)
        how=-skip-testing
    else
        tests=()
        how=-only-testing
    fi
    for t in $names; do tests+=("$how:$demo/$t"); done
    run "iphone-$((n + 1))" LoveAround "${sims[n]}" "${tests[@]}" &
    pids+=($!)
done
run watch LoveAroundWatch "${sims[phones]}" -only-testing:LoveAroundWatchUITests/DemoUITests &
pids+=($!)

failed=0
for p in "${pids[@]}"; do wait "$p" || failed=1; done
[ $failed = 0 ] && echo "all passed in ${SECONDS}s" || echo "FAILED, logs in $out"
exit $failed
