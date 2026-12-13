#!/usr/bin/env bats
#*****************************************************************************************
# generate-gitkeep.bats
#
# Tests for generate-gitkeep.sh, run end to end in a scratch git repository
#
# Author   :  Gary Ash <gary.ash@icloud.com>
# Created  :  12-Dec-2026  7:07pm
# Modified :
#
# Copyright © 2026 By Gary Ash All rights reserved.
#*****************************************************************************************

SCRIPT="$BATS_TEST_DIRNAME/../../scripts/generate-gitkeep.sh"

@test "only empty folders git does not ignore get a .gitkeep" {
	cd "$BATS_TEST_TMPDIR"
	git init -q
	printf 'ignored/\nignored-parent/\n' >.gitignore
	mkdir -p ignored ignored-parent/Foo.xctest kept
	run "$SCRIPT"
	created="$(find . -name .git -prune -o -name .gitkeep -print | sort)"
	echo "status: $status, output: $output, expected: './kept/.gitkeep', created: '$created'"
	[ "$status" -eq 0 ]
	[ "$created" = "./kept/.gitkeep" ]
}
