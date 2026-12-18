#!/usr/bin/env bash
set -euo pipefail
#*****************************************************************************************
# rebuild-python.sh
#
# Destroys the Python virtual environment at /opt/venv/python3 and rebuilds it on the latest
# Homebrew Python with the packages that were installed
#
# Author   :  Gary Ash <gary.ash@icloud.com>
# Created  :  17-Dec-2026  8:09pm
# Modified :  17-Dec-2026  8:46pm
#
# Copyright © 2026 By Gary Ash All rights reserved.
#*****************************************************************************************

VENV="/opt/venv/python3"

installed_packages() {
	"$VENV/bin/python3" -m pip list --format=freeze | awk -F'==' '$1 != "pip" { print $1 }'
}

main() {
	local cache_dir="${XDG_CACHE_HOME:-$HOME/.cache}/rebuild-python"
	local packages_file="$cache_dir/packages.txt"
	local unfinished="$cache_dir/unfinished"
	local python

	mkdir -p "$cache_dir"
	# The marker means an earlier rebuild died after clearing the venv, so keep its saved
	# list and add to it, and the half-built venv may not be able to list anything
	if [[ ! -e $unfinished ]]; then
		: >"$packages_file"
	fi
	if ! installed_packages >>"$packages_file" && [[ ! -e $unfinished ]]; then
		printf 'rebuild-python: cannot read the installed package list\n' >&2
		return 1
	fi
	sort -u -o "$packages_file" "$packages_file"
	brew install python3
	python="$(brew --prefix python3)/libexec/bin/python3"
	touch "$unfinished"
	"$python" -m venv --clear "$VENV"
	"$VENV/bin/python3" -m pip install -r "$packages_file"
	rm "$unfinished"
}

if [[ ${BASH_SOURCE[0]} == "$0" ]]; then
	main "${@}"
fi
