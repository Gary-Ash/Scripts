#!/usr/bin/env bats
#*****************************************************************************************
# bootstrap.bats
#
# Tests for bootstrap.sh, which is sourced rather than run so nothing is installed, with
# scratch directories standing in for $HOME and the dot files repository
#
# Author   :  Gary Ash <gary.ash@icloud.com>
# Created  :   1-Dec-2026  3:48pm
# Modified :  17-Dec-2026 10:09pm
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

@test "installAITools installs settings.json with {{HOME}} expanded" {
	local ai_tools="$BATS_TEST_TMPDIR/AI-Tools"
	mkdir -p "$ai_tools/skills"
	printf 'claude\n' >"$ai_tools/CLAUDE.md"
	printf 'statusline\n' >"$ai_tools/statusline.pl"
	printf '%s\n' '{"statusLine": {"command": "{{HOME}}/.claude/statusline.pl"}}' >"$ai_tools/settings.json"

	run installAITools "$ai_tools"

	[ "$status" -eq 0 ]
	run cat "$HOME/.claude/settings.json"
	[ "$output" = "{\"statusLine\": {\"command\": \"$HOME/.claude/statusline.pl\"}}" ]
}

@test "installAITools installs github-mcp-wrapper.sh as an executable" {
	local ai_tools="$BATS_TEST_TMPDIR/AI-Tools"
	mkdir -p "$ai_tools/skills"
	printf 'claude\n' >"$ai_tools/CLAUDE.md"
	printf 'statusline\n' >"$ai_tools/statusline.pl"
	printf '#!/usr/bin/env bash\nexec true\n' >"$ai_tools/github-mcp-wrapper.sh"
	chmod 644 "$ai_tools/github-mcp-wrapper.sh"

	run installAITools "$ai_tools"

	[ "$status" -eq 0 ]
	run cat "$HOME/.claude/github-mcp-wrapper.sh"
	[ "$output" = $'#!/usr/bin/env bash\nexec true' ]
	[ -x "$HOME/.claude/github-mcp-wrapper.sh" ]
}

@test "installAITools installs installed_plugins.json with {{HOME}} expanded" {
	local ai_tools="$BATS_TEST_TMPDIR/AI-Tools"
	mkdir -p "$ai_tools/skills" "$ai_tools/plugins"
	printf 'claude\n' >"$ai_tools/CLAUDE.md"
	printf 'statusline\n' >"$ai_tools/statusline.pl"
	printf '%s\n' '{"installPath": "{{HOME}}/.claude/plugins/cache/demo/1.0.0"}' >"$ai_tools/plugins/installed_plugins.json"

	run installAITools "$ai_tools"

	[ "$status" -eq 0 ]
	run cat "$HOME/.claude/plugins/installed_plugins.json"
	[ "$output" = "{\"installPath\": \"$HOME/.claude/plugins/cache/demo/1.0.0\"}" ]
}

@test "installAITools installs known_marketplaces.json with {{HOME}} expanded" {
	local ai_tools="$BATS_TEST_TMPDIR/AI-Tools"
	mkdir -p "$ai_tools/skills" "$ai_tools/plugins"
	printf 'claude\n' >"$ai_tools/CLAUDE.md"
	printf 'statusline\n' >"$ai_tools/statusline.pl"
	printf '%s\n' '{"demo": {"installLocation": "{{HOME}}/.claude/plugins/marketplaces/demo"}}' >"$ai_tools/plugins/known_marketplaces.json"

	run installAITools "$ai_tools"

	[ "$status" -eq 0 ]
	run cat "$HOME/.claude/plugins/known_marketplaces.json"
	[ "$output" = "{\"demo\": {\"installLocation\": \"$HOME/.claude/plugins/marketplaces/demo\"}}" ]
}

@test "createPythonVenv creates the venv with the latest Homebrew Python after installing it" {
	PYTHON_VENV="$BATS_TEST_TMPDIR/venv"
	mkdir -p "$BATS_TEST_TMPDIR/bin" "$BATS_TEST_TMPDIR/homebrew-python/bin"
	cat >"$BATS_TEST_TMPDIR/bin/brew" <<-'STUB'
		#!/usr/bin/env bash
		if [[ "$*" == "--prefix python3" ]]; then
			printf '%s\n' "$BATS_TEST_TMPDIR/homebrew-python"
		else
			printf 'brew %s\n' "$*" >>"$BATS_TEST_TMPDIR/calls"
		fi
	STUB
	cat >"$BATS_TEST_TMPDIR/homebrew-python/bin/python3" <<-'STUB'
		#!/usr/bin/env bash
		printf 'homebrew-python %s\n' "$*" >>"$BATS_TEST_TMPDIR/calls"
	STUB
	chmod +x "$BATS_TEST_TMPDIR/bin/brew" "$BATS_TEST_TMPDIR/homebrew-python/bin/python3"
	touch "$BATS_TEST_TMPDIR/calls"
	PATH="$BATS_TEST_TMPDIR/bin:$PATH"

	run createPythonVenv

	[ "$status" -eq 0 ]
	[ "$(cat "$BATS_TEST_TMPDIR/calls")" = "brew install python3
homebrew-python -m venv $PYTHON_VENV" ]
}
