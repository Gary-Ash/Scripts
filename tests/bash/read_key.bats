#!/usr/bin/env bats
#*****************************************************************************************
# read_key.bats
#
# Tests for read_key.sh, run in a child bash with the keypress supplied on stdin
#
# Author   :  Gary Ash <gary.ash@icloud.com>
# Created  :  29-Nov-2026  9:21pm
# Modified :
#
# Copyright © 2026 By Gary Ash All rights reserved.
#*****************************************************************************************

LIB="$BATS_TEST_DIRNAME/../../lib/shell/lib/read_key.sh"

@test "read_key prints only the first character of its input" {
	run /usr/bin/timeout 5 bash -c "source \"\$1\"; read_key 'Proceed? ' <<<yes 2>/dev/null" _ "$LIB"

	[ "$status" -eq 0 ]
	[ "$output" = "y" ]
}
