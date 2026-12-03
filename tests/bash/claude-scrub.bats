#!/usr/bin/env bats
#*****************************************************************************************
# claude-scrub.bats
#
# Tests for claude-scrub.sh, run against sample JSON standing in for .claude.json
#
# Author   :  Gary Ash <gary.ash@icloud.com>
# Created  :   1-Dec-2026  4:07pm
# Modified :   3-Dec-2026  4:11pm
#
# Copyright © 2026 By Gary Ash All rights reserved.
#*****************************************************************************************

SCRIPT="$BATS_TEST_DIRNAME/../../lib/shell/lib/claude-scrub.sh"

setup() {
	# shellcheck source=/dev/null
	source "$SCRIPT"
}

# assert_identity_filter_removes KEY JSON - KEY is gone from the scrubbed JSON and
# autoUpdates is still false
assert_identity_filter_removes() {
	local key="$1" json="$2"

	printf '%s\n' "$json" >"$BATS_TEST_TMPDIR/claude.json"

	run jq "$(claude_scrub_filter identity)" "$BATS_TEST_TMPDIR/claude.json"

	[ "$status" -eq 0 ]
	printf '%s\n' "$output" >"$BATS_TEST_TMPDIR/scrubbed.json"
	run jq '.autoUpdates' "$BATS_TEST_TMPDIR/scrubbed.json"
	[ "$output" = "false" ]
	run jq "has(\"$key\")" "$BATS_TEST_TMPDIR/scrubbed.json"
	[ "$output" = "false" ]
}

@test "the identity filter removes trainingConsentSettledAt" {
	assert_identity_filter_removes "trainingConsentSettledAt" \
		'{"trainingConsentSettledAt": {"account-id/org-id": 1}, "autoUpdates": false}'
}

@test "the identity filter removes unusedLimitResetStatusCache" {
	assert_identity_filter_removes "unusedLimitResetStatusCache" \
		'{"unusedLimitResetStatusCache": {"accountUuid": "account-id"}, "autoUpdates": false}'
}

@test "the identity filter removes privacyCheckupCache" {
	assert_identity_filter_removes "privacyCheckupCache" \
		'{"privacyCheckupCache": {"account-id": {"orgUuid": "org-id"}}, "autoUpdates": false}'
}

@test "the identity filter removes lowerAutoWindowAskedOf" {
	assert_identity_filter_removes "lowerAutoWindowAskedOf" \
		'{"lowerAutoWindowAskedOf": ["account-id"], "autoUpdates": false}'
}

@test "the identity filter removes lowerAutoWindowToldTo" {
	assert_identity_filter_removes "lowerAutoWindowToldTo" \
		'{"lowerAutoWindowToldTo": ["account-id"], "autoUpdates": false}'
}

@test "the identity filter removes apiCreditLinkStatusCache" {
	assert_identity_filter_removes "apiCreditLinkStatusCache" \
		'{"apiCreditLinkStatusCache": {"account-id:org-id:console": {"asks": 1}}, "autoUpdates": false}'
}
