#!/usr/bin/env bats
#*****************************************************************************************
# rebuild-python.bats
#
# Tests for rebuild-python.sh, run against a stub virtual environment and a stub brew so the
# real Python is never touched
#
# Author   :  Gary Ash <gary.ash@icloud.com>
# Created  :  17-Dec-2026  8:09pm
# Modified :  17-Dec-2026  8:46pm
#
# Copyright © 2026 By Gary Ash All rights reserved.
#*****************************************************************************************

SCRIPT="$BATS_TEST_DIRNAME/../../scripts/rebuild-python.sh"

setup() {
	# shellcheck source=/dev/null
	source "$SCRIPT"
	VENV="$BATS_TEST_TMPDIR/venv"
	mkdir -p "$VENV/bin" "$BATS_TEST_TMPDIR/homebrew-python/libexec/bin" "$BATS_TEST_TMPDIR/bin"
	PATH="$BATS_TEST_TMPDIR/bin:$PATH"
	export XDG_CACHE_HOME="$BATS_TEST_TMPDIR/cache"
}

# writes stdin to an executable stub at path $1
stub() {
	cat >"$1"
	chmod +x "$1"
}

# writes a stub at path $2 that appends "$1 <args>" to $BATS_TEST_TMPDIR/calls, then runs stdin
logged_stub() {
	{
		cat <<-EOF
			#!/usr/bin/env bash
			printf '%s %s\n' '$1' "\$*" >>"\$BATS_TEST_TMPDIR/calls"
		EOF
		cat
	} | stub "$2"
}

# stubs the venv's python3 from before the rebuild, with packaging, pip, and ruff installed
stub_old_venv() {
	logged_stub old-venv-python "$VENV/bin/python3" <<-'EOF'
		if [[ "$1 $2 $3" == "-m pip list" ]]; then
			printf '%s\n' 'packaging==25.0' 'pip==25.3' 'ruff==0.14.5'
		fi
	EOF
}

# stubs brew and its python3, whose "-m venv --clear" puts a logged python3 in the venv
stub_homebrew() {
	logged_stub new-venv-python "$BATS_TEST_TMPDIR/new-venv-python" </dev/null
	logged_stub homebrew-python "$BATS_TEST_TMPDIR/homebrew-python/libexec/bin/python3" <<-'EOF'
		if [[ "$1 $2 $3" == "-m venv --clear" ]]; then
			cp "$BATS_TEST_TMPDIR/new-venv-python" "$4/bin/python3"
		fi
	EOF
	logged_stub brew "$BATS_TEST_TMPDIR/bin/brew" <<-'EOF'
		if [[ "$*" == "--prefix python3" ]]; then
			printf '%s\n' "$BATS_TEST_TMPDIR/homebrew-python"
		fi
	EOF
}

# runs main in a child bash, so a failing step aborts it as it does in real use
run_main_with_errexit() {
	run bash -c 'source "$1"; VENV="$2"; main' _ "$SCRIPT" "$BATS_TEST_TMPDIR/venv"
}

@test "installed_packages prints package names without versions and skips pip" {
	stub "$VENV/bin/python3" <<-'EOF'
		#!/usr/bin/env bash
		if [[ "$*" == "-m pip list --format=freeze" ]]; then
			printf '%s\n' 'packaging==25.0' 'pip==25.3' 'pipdeptree==2.30.0' 'ruff==0.14.5'
		fi
	EOF

	run installed_packages

	[ "$status" -eq 0 ]
	[ "$output" = $'packaging\npipdeptree\nruff' ]
}

@test "main rebuilds the venv on the latest Homebrew Python and reinstalls the saved packages" {
	stub_old_venv
	stub_homebrew

	run main

	[ "$status" -eq 0 ]
	[ "$(grep -v -E '^(brew --prefix|old-venv-python -m pip list)' "$BATS_TEST_TMPDIR/calls")" = "brew install python3
homebrew-python -m venv --clear $BATS_TEST_TMPDIR/venv
new-venv-python -m pip install -r $BATS_TEST_TMPDIR/cache/rebuild-python/packages.txt" ]
	[ "$(cat "$XDG_CACHE_HOME/rebuild-python/packages.txt")" = $'packaging\nruff' ]
	[ "$(grep -n -m 1 '^old-venv-python -m pip list' "$BATS_TEST_TMPDIR/calls" | cut -d : -f 1)" -lt "$(grep -n -m 1 '^homebrew-python -m venv' "$BATS_TEST_TMPDIR/calls" | cut -d : -f 1)" ]
}

@test "main stops before recreating the venv when the package list cannot be read" {
	logged_stub old-venv-python "$VENV/bin/python3" <<-'EOF'
		if [[ "$1 $2 $3" == "-m pip list" ]]; then
			printf '%s\n' 'No module named pip' >&2
			exit 1
		fi
	EOF
	stub_homebrew

	run main

	[ "$status" -ne 0 ]
	# proves the log exists, so the empty match below means no such calls were made
	grep -q '^old-venv-python -m pip list' "$BATS_TEST_TMPDIR/calls"
	[ "$(awk '/^brew install|^homebrew-python -m venv|-m pip install/' "$BATS_TEST_TMPDIR/calls")" = "" ]
	[[ "$output" == *"cannot read the installed package list"* ]]
}

@test "main reinstalls the packages saved before a failed package install when rerun" {
	stub_old_venv
	stub_homebrew
	logged_stub new-venv-python "$BATS_TEST_TMPDIR/new-venv-python" <<-'EOF'
		if [[ "$1 $2 $3" == "-m pip list" ]]; then
			printf '%s\n' 'pip==25.3'
		elif [[ "$1 $2 $3" == "-m pip install" && -e "$BATS_TEST_TMPDIR/pip-install-fails" ]]; then
			exit 1
		fi
	EOF

	touch "$BATS_TEST_TMPDIR/pip-install-fails"
	run_main_with_errexit
	[ "$status" -ne 0 ]

	rm "$BATS_TEST_TMPDIR/pip-install-fails" "$BATS_TEST_TMPDIR/calls"
	run_main_with_errexit
	[ "$status" -eq 0 ]
	[ "$(cat "$XDG_CACHE_HOME/rebuild-python/packages.txt")" = $'packaging\nruff' ]
	grep -q -x -F "new-venv-python -m pip install -r $BATS_TEST_TMPDIR/cache/rebuild-python/packages.txt" "$BATS_TEST_TMPDIR/calls"
}

@test "main goes ahead with the saved packages when rerun after a failed rebuild left no readable package list" {
	stub_old_venv
	stub_homebrew
	logged_stub homebrew-python "$BATS_TEST_TMPDIR/homebrew-python/libexec/bin/python3" <<-'EOF'
		if [[ "$1 $2 $3" == "-m venv --clear" ]]; then
			if [[ -e "$BATS_TEST_TMPDIR/venv-fails" ]]; then
				rm "$4/bin/python3"
				exit 1
			fi
			cp "$BATS_TEST_TMPDIR/new-venv-python" "$4/bin/python3"
		fi
	EOF

	touch "$BATS_TEST_TMPDIR/venv-fails"
	run_main_with_errexit
	[ "$status" -ne 0 ]
	# proves the first run got as far as wiping the venv
	[ ! -e "$VENV/bin/python3" ]

	rm "$BATS_TEST_TMPDIR/venv-fails" "$BATS_TEST_TMPDIR/calls"
	run_main_with_errexit
	[ "$status" -eq 0 ]
	[ "$(cat "$XDG_CACHE_HOME/rebuild-python/packages.txt")" = $'packaging\nruff' ]
	grep -q -x -F "new-venv-python -m pip install -r $BATS_TEST_TMPDIR/cache/rebuild-python/packages.txt" "$BATS_TEST_TMPDIR/calls"
}
