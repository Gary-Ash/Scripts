#!/usr/bin/env bats
#*****************************************************************************************
# template-testflight-workflow.bats
#
# Tests for the TestFlight and App Store workflows in the Xcode templates
#
# Author   :  Gary Ash <gary.ash@icloud.com>
# Created  :  22-Dec-2026 10:33pm
# Modified :  22-Dec-2026 11:07pm
#
# Copyright © 2026 By Gary Ash All rights reserved.
#*****************************************************************************************

WORKFLOWS="$BATS_TEST_DIRNAME/../../templates/Xcode/_Files/.github/workflows"

setup() {
	export HOME="$BATS_TEST_TMPDIR/home"
	export RUNNER_TEMP="$BATS_TEST_TMPDIR/runner"

	# a stand-in for xcodebuild that logs an archive's arguments, one per line; the project
	# supports PROJECT_PLATFORMS, when a test exports one, or iOS; its schemes are
	# PROJECT_SCHEMES, a list of JSON strings, when a test exports one, or Demo, and any
	# other scheme is an error
	BIN="$BATS_TEST_TMPDIR/bin"
	export ARCHIVE_LOG="$BATS_TEST_TMPDIR/archive.log"
	mkdir -p "$BIN" "$HOME" "$RUNNER_TEMP"
	: >"$ARCHIVE_LOG"

	cat >"$BIN/xcodebuild" <<'STUB'
#!/usr/bin/env bash
schemes="${PROJECT_SCHEMES:-\"Demo\"}"

require_listed_scheme() {
	local scheme
	scheme="$(printf '%s\n' "$@" | grep -A1 -Fx -e -scheme | tail -n 1)"
	if [[ "$schemes" != *"\"$scheme\""* ]]; then
		echo "xcodebuild: error: The project does not contain a scheme named \"$scheme\"." >&2
		exit 65
	fi
}

case " $* " in
*" -list "*)
	echo '{"project":{"schemes":['"$schemes"']}}'
	;;
*" -showBuildSettings "*)
	require_listed_scheme "$@"
	echo '[{"action":"build","target":"Demo","buildSettings":{"SUPPORTED_PLATFORMS":"'"${PROJECT_PLATFORMS:-iphoneos iphonesimulator}"'"}}]'
	;;
*" archive "*)
	require_listed_scheme "$@"
	printf '%s\n' "$@" >>"$ARCHIVE_LOG"
	;;
esac
STUB
	chmod +x "$BIN/xcodebuild"

	# a stand-in for xcrun that finds no devices
	printf '#!/usr/bin/env bash\n' >"$BIN/xcrun"
	chmod +x "$BIN/xcrun"

	mkdir -p "$BATS_TEST_TMPDIR/project/Demo.xcodeproj"
	cd "$BATS_TEST_TMPDIR/project"
}

load_build_archive() {
	# the shell code of a workflow job's "Build archive" step and the job's environment,
	# filled in as the project generator and GitHub do
	local workflow="$1" job="$2"
	STEP="$BATS_TEST_TMPDIR/build-archive.sh"
	JOB_ENV="$BATS_TEST_TMPDIR/job-env.sh"
	/usr/bin/ruby -ryaml -rshellwords - "$WORKFLOWS/$workflow" "$job" "$STEP" "$JOB_ENV" <<'RUBY'
workflow, job_id, step_file, env_file = ARGV
fill_in = ->(text) { text.to_s.gsub("__PROJECT_NAME__", "Demo").gsub(/\$\{\{.*?\}\}/, "dummy") }
job = YAML.load_file(workflow)["jobs"][job_id]
step = job["steps"].find { |candidate| candidate["name"] == "Build archive" }
File.write(step_file, fill_in.(step["run"]))
File.write(env_file, job["env"].map { |name, value| "export #{name}=#{fill_in.(value).shellescape}\n" }.join)
RUBY
	# shellcheck source=/dev/null
	source "$JOB_ENV"
}

run_build_archive() {
	# GitHub runs a step with bash -e; only the system directories follow the stub
	run env PATH="$BIN:/usr/bin:/bin:/usr/sbin:/sbin" bash -e "$STEP"
}

archive_argument() {
	grep -A1 -Fx -e "$1" "$ARCHIVE_LOG" | tail -n 1
}

@test "a project that doesn't support iOS is archived for macOS" {
	load_build_archive testflight.yaml testflight
	export PROJECT_PLATFORMS="macosx"

	run_build_archive

	echo "$output"
	diff - <(archive_argument -destination; archive_argument -scheme; archive_argument -configuration) <<'EXPECTED'
generic/platform=macOS
Demo
TestFlight
EXPECTED
	[ "$status" -eq 0 ]
}

@test "a project without a scheme of its own name is archived with its first scheme" {
	load_build_archive testflight.yaml testflight
	export PROJECT_SCHEMES='"Demo iOS","Demo macOS","Demo tvOS"'

	run_build_archive

	echo "$output"
	diff - <(archive_argument -scheme; archive_argument -destination) <<'EXPECTED'
Demo iOS
generic/platform=iOS
EXPECTED
	[ "$status" -eq 0 ]
}

@test "a project that doesn't support iOS is archived for macOS for the App Store" {
	load_build_archive app-store-release.yaml release
	export PROJECT_PLATFORMS="macosx"

	run_build_archive

	echo "$output"
	diff - <(archive_argument -destination; archive_argument -scheme) <<'EXPECTED'
generic/platform=macOS
Demo
EXPECTED
	[ "$status" -eq 0 ]
}

@test "a project without a scheme of its own name is archived with its first scheme for the App Store" {
	load_build_archive app-store-release.yaml release
	export PROJECT_SCHEMES='"Demo iOS","Demo macOS","Demo tvOS"'

	run_build_archive

	echo "$output"
	diff - <(archive_argument -scheme; archive_argument -destination) <<'EXPECTED'
Demo iOS
generic/platform=iOS
EXPECTED
	[ "$status" -eq 0 ]
}
