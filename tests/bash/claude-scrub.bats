#!/usr/bin/env bats
#*****************************************************************************************
# claude-scrub.bats
#
# Tests for claude-scrub.sh, run against sample JSON standing in for .claude.json
#
# Author   :  Gary Ash <gary.ash@icloud.com>
# Created  :   1-Dec-2026  4:07pm
# Modified :   1-Dec-2026  4:12pm
#
# Copyright © 2026 By Gary Ash All rights reserved.
#*****************************************************************************************

SCRIPT="$BATS_TEST_DIRNAME/../../lib/shell/lib/claude-scrub.sh"

setup() {
	# shellcheck source=/dev/null
	source "$SCRIPT"
}

@test "the identity filter removes trainingConsentSettledAt" {
	printf '{"trainingConsentSettledAt": {"account-id/org-id": 1}, "autoUpdates": false}\n' >"$BATS_TEST_TMPDIR/claude.json"

	run jq "$(claude_scrub_filter identity)" "$BATS_TEST_TMPDIR/claude.json"

	[ "$status" -eq 0 ]
	printf '%s\n' "$output" >"$BATS_TEST_TMPDIR/scrubbed.json"
	run jq '.autoUpdates' "$BATS_TEST_TMPDIR/scrubbed.json"
	[ "$output" = "false" ]
	run jq 'has("trainingConsentSettledAt")' "$BATS_TEST_TMPDIR/scrubbed.json"
	[ "$output" = "false" ]
}

@test "the identity filter removes unusedLimitResetStatusCache" {
	printf '{"unusedLimitResetStatusCache": {"accountUuid": "account-id"}, "autoUpdates": false}\n' >"$BATS_TEST_TMPDIR/claude.json"

	run jq "$(claude_scrub_filter identity)" "$BATS_TEST_TMPDIR/claude.json"

	[ "$status" -eq 0 ]
	printf '%s\n' "$output" >"$BATS_TEST_TMPDIR/scrubbed.json"
	run jq '.autoUpdates' "$BATS_TEST_TMPDIR/scrubbed.json"
	[ "$output" = "false" ]
	run jq 'has("unusedLimitResetStatusCache")' "$BATS_TEST_TMPDIR/scrubbed.json"
	[ "$output" = "false" ]
}
