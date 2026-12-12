#!/usr/bin/env bats
#*****************************************************************************************
# sync-mac.bats
#
# Tests for sync-mac.sh, run against a scratch directory standing in for $HOME with a
# stub sshpass that records the rsync commands instead of reaching another Mac
#
# Author   :  Gary Ash <gary.ash@icloud.com>
# Created  :  11-Dec-2026  7:54pm
# Modified :
#
# Copyright © 2026 By Gary Ash All rights reserved.
#*****************************************************************************************

SCRIPT="$BATS_TEST_DIRNAME/../../scripts/sync-mac.sh"

setup() {
	export HOME="$BATS_TEST_TMPDIR/home"
	mkdir -p "$HOME/Developer"

	export SSHPASS_LOG="$BATS_TEST_TMPDIR/sshpass.log"
	local bin="$BATS_TEST_TMPDIR/bin"
	mkdir -p "$bin"
	printf '#!/usr/bin/env bash\nprintf "%%s\\n" "$*" >>"$SSHPASS_LOG"\n' >"$bin/sshpass"
	chmod +x "$bin/sshpass"
	export PATH="$bin:$PATH"

	# the script runs main when sourced, so load it without its last line
	sed '$d' "$SCRIPT" >"$BATS_TEST_TMPDIR/sync-mac-functions.sh"
}

@test "the directory sync excludes .ruff_cache folders" {
	run bash -c 'source "$1"; sync_directories user@target' _ "$BATS_TEST_TMPDIR/sync-mac-functions.sh"

	[ "$status" -eq 0 ]
	grep -F -- "$HOME/Developer/ user@target:" "$SSHPASS_LOG" | grep -qF -- "--exclude=.ruff_cache"
}
