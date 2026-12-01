#!/usr/bin/env bats
#*****************************************************************************************
# bootstrap.bats
#
# Tests for bootstrap.sh, which is sourced rather than run so nothing is installed, with
# scratch directories standing in for $HOME and the dot files repository
#
# Author   :  Gary Ash <gary.ash@icloud.com>
# Created  :   1-Dec-2026  3:48pm
# Modified :   1-Dec-2026  3:55pm
#
# Copyright © 2026 By Gary Ash All rights reserved.
#*****************************************************************************************

SCRIPT="$BATS_TEST_DIRNAME/../../scripts/bootstrap.sh"

setup() {
	# scratch stand-ins for $HOME and the dotfiles folder, in place before the script
	# is sourced so the real home folder can't be written to
	export HOME="$BATS_TEST_TMPDIR/home"
	mkdir -p "$HOME" "$BATS_TEST_TMPDIR/dotfiles/home"
	cd "$BATS_TEST_TMPDIR/dotfiles" || return 1

	# shellcheck source=/dev/null
	source "$SCRIPT"
}

@test "an existing config.local in HOME is kept when the home files are installed" {
	mkdir -p home/.config/git "$HOME/.config/git"
	printf 'shared\n' >home/.config/git/config
	printf 'from the repo copy\n' >home/.config/git/config.local
	printf 'mine\n' >"$HOME/.config/git/config.local"

	run installHomeFiles

	[ "$status" -eq 0 ]
	[ -f "$HOME/.config/git/config" ]
	run cat "$HOME/.config/git/config.local"
	[ "$output" = "mine" ]
}

@test "config.local is installed when HOME does not have one" {
	mkdir -p home/.config/git
	printf 'from the repo copy\n' >home/.config/git/config.local

	run installHomeFiles

	[ "$status" -eq 0 ]
	run cat "$HOME/.config/git/config.local"
	[ "$output" = "from the repo copy" ]
}
