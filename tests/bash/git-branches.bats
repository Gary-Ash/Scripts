#!/usr/bin/env bats
#*****************************************************************************************
# git-branches.bats
#
# Tests for git-branches.sh, run end to end in a scratch git repository
#
# Author   :  Gary Ash <gary.ash@icloud.com>
# Created  :   9-Dec-2026  8:30pm
# Modified :
#
# Copyright © 2026 By Gary Ash All rights reserved.
#*****************************************************************************************

SCRIPT="$BATS_TEST_DIRNAME/../../scripts/git-branches.sh"

@test "a repository with no commits is refused with a request for an initial commit and gets no branches" {
	cd "$BATS_TEST_TMPDIR"
	git init -q
	run "$SCRIPT"
	echo "status: $status, output: $output, branches: '$(git branch --list)'"
	[ "$status" -ne 0 ]
	[[ $output == *"initial commit"* ]]
	[ -z "$(git branch --list)" ]
}
