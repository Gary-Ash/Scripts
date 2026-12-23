#!/usr/bin/env bats
#*****************************************************************************************
# template-ci.bats
#
# Tests for the ci.sh that every generated Xcode project gets, with Xcode's tools
# replaced by stubs
#
# Author   :  Gary Ash <gary.ash@icloud.com>
# Created  :  22-Dec-2026  8:23pm
# Modified :  22-Dec-2026 10:29pm
#
# Copyright © 2026 By Gary Ash All rights reserved.
#*****************************************************************************************

SCRIPT="$BATS_TEST_DIRNAME/../../templates/Xcode/_Files/BuildEnv/ci.sh"

setup() {
	# keep the user's zsh startup files, which can change PATH, out of the test
	export HOME="$BATS_TEST_TMPDIR/home"

	# stand-ins for Xcode's tools and the runner's macOS version; the xcodebuild stub
	# logs the arguments of each build or test run, and fails the runs and build settings
	# reads matching the pattern in XCODEBUILD_FAIL, when a test exports one, with code 65;
	# the project supports PROJECT_PLATFORMS, when a test exports one, or iOS and macOS;
	# the sw_vers stub prints RUNNER_MACOS, when a test exports one, or 27.3;
	# the xcrun stub lists one simulator, laid out as xctrace does, and the physical device
	# in CONNECTED_DEVICE, when a test exports one, ahead of it
	BIN="$BATS_TEST_TMPDIR/bin"
	export XCODEBUILD_LOG="$BATS_TEST_TMPDIR/xcodebuild.log"
	mkdir -p "$BIN"
	: >"$XCODEBUILD_LOG"

	cat >"$BIN/xcodebuild" <<'STUB'
#!/usr/bin/env bash
fail_if_matching() {
	if [[ -n "${XCODEBUILD_FAIL:-}" && "$*" == $XCODEBUILD_FAIL ]]; then
		exit 65
	fi
}

case " $* " in
*" -list "*)
	echo '{"project":{"schemes":["Demo"]}}'
	;;
*" -showBuildSettings "*)
	fail_if_matching "$@"
	echo '[{"action":"build","target":"Demo","buildSettings":{"SUPPORTED_PLATFORMS":"'"${PROJECT_PLATFORMS:-iphoneos iphonesimulator macosx}"'","MACOSX_DEPLOYMENT_TARGET":"26.0"}}]'
	;;
*)
	echo "$*" >>"$XCODEBUILD_LOG"
	fail_if_matching "$@"
	;;
esac
STUB
	cat >"$BIN/xcrun" <<'STUB'
#!/usr/bin/env bash
echo "== Devices =="
echo "Some Mac (12345678-ABCD)"
if [[ -n "${CONNECTED_DEVICE:-}" ]]; then
	echo "$CONNECTED_DEVICE"
fi
echo
echo "== Devices Offline =="
echo
echo "== Simulators =="
echo "iPhone 17 Simulator (27.3) (UDID)"
STUB
	cat >"$BIN/sw_vers" <<'STUB'
#!/usr/bin/env bash
echo "${RUNNER_MACOS:-27.3}"
STUB
	chmod +x "$BIN/xcodebuild" "$BIN/xcrun" "$BIN/sw_vers"

	# a project whose bundle holds only project.xcproj
	mkdir -p "$BATS_TEST_TMPDIR/project/Demo.xcodeproj"
	: >"$BATS_TEST_TMPDIR/project/Demo.xcodeproj/project.xcproj"
	cd "$BATS_TEST_TMPDIR/project"
}

run_ci() {
	# only the system directories follow the stubs, so an installed xcpretty is not found
	run env PATH="$BIN:/usr/bin:/bin:/usr/sbin:/sbin" zsh "$SCRIPT"
}

@test "a project holding only project.xcproj is tested on every platform its build settings support" {
	run_ci

	echo "$output"
	diff - "$XCODEBUILD_LOG" <<'EXPECTED'
build-for-testing -quiet -project ./Demo.xcodeproj -scheme Demo -destination platform=iOS Simulator,name=iPhone 17
test-without-building -quiet -project ./Demo.xcodeproj -scheme Demo -destination platform=iOS Simulator,name=iPhone 17
build-for-testing -quiet -project ./Demo.xcodeproj -scheme Demo -destination platform=macOS
test-without-building -quiet -project ./Demo.xcodeproj -scheme Demo -destination platform=macOS
EXPECTED
	[ "$status" -eq 0 ]
}

@test "failing iOS tests fail the run after the macOS tests have still run" {
	export XCODEBUILD_FAIL="test-without-building *platform=iOS Simulator,*"

	run_ci

	echo "$output"
	grep "platform=macOS" "$XCODEBUILD_LOG" | diff - <(
		cat <<'EXPECTED'
build-for-testing -quiet -project ./Demo.xcodeproj -scheme Demo -destination platform=macOS
test-without-building -quiet -project ./Demo.xcodeproj -scheme Demo -destination platform=macOS
EXPECTED
	)
	echo "exit status: expected non-zero, got $status"
	[ "$status" -ne 0 ]
}

@test "unreadable build settings are reported and fail the run with nothing built or tested" {
	export XCODEBUILD_FAIL="*-showBuildSettings*"

	run_ci

	echo "expected the line: Unable to get the project settings"
	echo "got status $status and output: $output"
	diff /dev/null "$XCODEBUILD_LOG"
	grep -Fx "Unable to get the project settings" <<<"$output"
	[ "$status" -ne 0 ]
}

@test "macOS tests run when the runner's macOS equals the deployment target" {
	export RUNNER_MACOS="26.0"

	run_ci

	echo "$output"
	grep "platform=macOS" "$XCODEBUILD_LOG" | diff - <(
		cat <<'EXPECTED'
build-for-testing -quiet -project ./Demo.xcodeproj -scheme Demo -destination platform=macOS
test-without-building -quiet -project ./Demo.xcodeproj -scheme Demo -destination platform=macOS
EXPECTED
	)
	[ "$status" -eq 0 ]
}

@test "a project with no platform this macOS can test is reported and fails the run" {
	export PROJECT_PLATFORMS="macosx"
	export RUNNER_MACOS="15.7"

	run_ci

	echo "expected the line: No tests were run: this macOS can't test any platform the project supports"
	echo "got status $status and output: $output"
	diff /dev/null "$XCODEBUILD_LOG"
	grep -Fx "No tests were run: this macOS can't test any platform the project supports" <<<"$output"
	[ "$status" -ne 0 ]
}

@test "iOS tests run on a simulator when a physical iPhone is listed first" {
	export CONNECTED_DEVICE="Test iPhone (27.3.1) (00008130-0000000000000000)"

	run_ci

	echo "$output"
	grep "platform=iOS" "$XCODEBUILD_LOG" | diff - <(
		cat <<'EXPECTED'
build-for-testing -quiet -project ./Demo.xcodeproj -scheme Demo -destination platform=iOS Simulator,name=iPhone 17
test-without-building -quiet -project ./Demo.xcodeproj -scheme Demo -destination platform=iOS Simulator,name=iPhone 17
EXPECTED
	)
	[ "$status" -eq 0 ]
}
