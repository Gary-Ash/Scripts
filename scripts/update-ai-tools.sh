#!/usr/bin/env bash
set -euo pipefail
#*****************************************************************************************
# update-ai-tools.sh
#
# This script builds my Claude Code configuration, skills and agents into my AI-Tools
# working copy for review and commit
#
# Author   :  Gary Ash <gary.ash@icloud.com>
# Created  :  15-Oct-2026  9:55pm
# Modified :   3-Dec-2026  6:58pm
#
# Copyright © 2026 By Gary Ash All rights reserved.
#*****************************************************************************************

#*****************************************************************************************
# global variables
#*****************************************************************************************
readonly CLAUDE_DIR="${CLAUDE_DIR:-$HOME/.claude}"
readonly AI_TOOLS_REPO="${AI_TOOLS_REPO:-git@github.com:Gary-Ash/AI-Tools.git}"
readonly AI_TOOLS_DIR="${AI_TOOLS_DIR:-$HOME/Downloads/AI-Tools}"

readonly CONFIG_FILES=(
	"CLAUDE.md"
	"statusline.pl"
	"github-mcp-wrapper.sh"
)

# published with the home folder written as {{HOME}}
readonly HOME_TEMPLATED_FILES=(
	"settings.json"
	"plugins/installed_plugins.json"
)

readonly SKILLS=(
	"applescript-skill"
	"bash-skill"
	"cpp-skill"
	"file-header-skill"
	"git-commit-skill"
	"perl-skill"
	"python3-skill"
	"swift-skill"
	"tdd-skill"
)

#****************************************************************************************
# copy the configuration from ~/.claude into the repository working copy
#****************************************************************************************
buildRepository() {
	mkdir -p "$AI_TOOLS_DIR"

	for config_file in "${CONFIG_FILES[@]}"; do
		[[ -f "$CLAUDE_DIR/$config_file" ]] || continue
		cp -f "$CLAUDE_DIR/$config_file" "$AI_TOOLS_DIR/$config_file"
	done

	local contents
	for home_templated_file in "${HOME_TEMPLATED_FILES[@]}"; do
		[[ -f "$CLAUDE_DIR/$home_templated_file" ]] || continue
		contents="$(<"$CLAUDE_DIR/$home_templated_file")"
		mkdir -p "$(dirname "$AI_TOOLS_DIR/$home_templated_file")"
		printf '%s\n' "${contents//"$HOME"/'{{HOME}}'}" >"$AI_TOOLS_DIR/$home_templated_file"
	done

	if [[ -f "$CLAUDE_DIR/plugins/known_marketplaces.json" ]]; then
		contents="$(jq 'del(.[].lastUpdated)' "$CLAUDE_DIR/plugins/known_marketplaces.json")"
		mkdir -p "$AI_TOOLS_DIR/plugins"
		printf '%s\n' "${contents//"$HOME"/'{{HOME}}'}" >"$AI_TOOLS_DIR/plugins/known_marketplaces.json"
	fi

	mkdir -p "$AI_TOOLS_DIR/skills"
	for skill in "${SKILLS[@]}"; do
		if [[ -d "$CLAUDE_DIR/skills/$skill" ]]; then
			rsync -ac --delete --exclude=.DS_Store "$CLAUDE_DIR/skills/$skill" "$AI_TOOLS_DIR/skills/"
		fi
	done

	if [[ -d "$CLAUDE_DIR/agents" ]]; then
		rsync -ac --delete --exclude=.DS_Store "$CLAUDE_DIR/agents" "$AI_TOOLS_DIR/"
	fi
}

#****************************************************************************************
# make a fresh clone of my AI-Tools repository and copy the configuration into it
#****************************************************************************************
packageRepository() {
	# clone into a staging directory first — the existing working copy is only
	# removed once there is a complete replacement ready to take its place
	local -r staging="$AI_TOOLS_DIR.staging"

	rm -rf "$staging"

	if ! git clone --quiet "$AI_TOOLS_REPO" "$staging"; then
		echo "Unable to clone the repository, the existing one is untouched" >&2
		rm -rf "$staging"
		return 1
	fi

	rm -rf "$AI_TOOLS_DIR"
	mv "$staging" "$AI_TOOLS_DIR"

	buildRepository
}

#*****************************************************************************************
# script main line
#*****************************************************************************************
if [[ $# -gt 0 ]]; then
	case $1 in
		-h | --help)
			cat <<-EOF
				=================================================
				 Build the AI-Tools working copy for review
				=================================================
				   update-ai-tools.sh --help for this help message
				   update-ai-tools.sh --package rebuild the existing working copy without re-cloning it
			EOF
			exit 0
			;;

		-p | --package)
			buildRepository
			;;

		*)
			echo "Unknown option -- $1" >&2
			exit 1
			;;
	esac
else
	packageRepository
fi
