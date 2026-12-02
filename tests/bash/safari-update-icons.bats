#!/usr/bin/env bats
#*****************************************************************************************
# safari-update-icons.bats
#
# Tests for safari-update-icons.sh, run against stand-ins for scp and the keychain and a
# scratch directory standing in for $HOME
#
# Author   :  Gary Ash <gary.ash@icloud.com>
# Created  :   2-Dec-2026  3:16pm
# Modified :   2-Dec-2026  3:18pm
#
# Copyright © 2026 By Gary Ash All rights reserved.
#*****************************************************************************************

# fake_scp bodies are the stand-in's source, so they are single-quoted on purpose
# shellcheck disable=SC2016
SCRIPT="$BATS_TEST_DIRNAME/../../scripts/safari-update-icons.sh"

# a hang must fail the test rather than stall the suite
# shellcheck disable=SC2034  # read by bats
BATS_TEST_TIMEOUT=20

setup() {
	export HOME="$BATS_TEST_TMPDIR/home"
	mkdir -p "$HOME/Library/Safari/Favicon Cache"
	printf 'icon\n' >"$HOME/Library/Safari/Favicon Cache/icon.png"

	local bin="$BATS_TEST_TMPDIR/bin"
	mkdir -p "$bin"
	export PATH="$bin:$PATH"

	printf '#!/usr/bin/env bash\nprintf "secret\\n"\n' >"$bin/security"
	chmod +x "$bin/security"

	export UPLOADED="$BATS_TEST_TMPDIR/uploaded.zip"
}

fake_scp() {
	printf '#!/usr/bin/env bash\n%s\n' "$1" >"$BATS_TEST_TMPDIR/bin/scp"
	chmod +x "$BATS_TEST_TMPDIR/bin/scp"
}

@test "answers the capitalised keyboard-interactive Password prompt" {
	fake_scp 'printf "(user@host) Password: "; read -r pw; [[ $pw == secret ]] && cp "$1" "$UPLOADED"'

	run "$SCRIPT"

	[ "$status" -eq 0 ]
	unzip -l "$UPLOADED" | grep -q 'Favicon Cache/icon.png'
}

@test "fails instead of hanging when the password is rejected" {
	fake_scp 'while true; do printf "password: "; read -r pw; printf "\nPermission denied, please try again.\n"; done'

	run "$SCRIPT"

	[ "$status" -ne 0 ]
}

@test "keeps the archive and fails when scp fails" {
	fake_scp 'printf "password: "; read -r pw; exit 1'

	run "$SCRIPT"

	[ "$status" -ne 0 ]
	[[ $output == *"Upload failed"* ]]
	archive="${output##*archive kept at }"
	archive="${archive%%$'\n'*}"
	[ -f "$archive" ]
}
