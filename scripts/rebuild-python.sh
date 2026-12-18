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
# Modified :  17-Dec-2026  8:22pm
#
# Copyright © 2026 By Gary Ash All rights reserved.
#*****************************************************************************************

VENV="/opt/venv/python3"

installed_packages() {
	"$VENV/bin/python3" -m pip list --format=freeze | awk -F'==' '$1 != "pip" { print $1 }'
}

main() {
	local packages_file="${XDG_CACHE_HOME:-$HOME/.cache}/rebuild-python/packages.txt"
	local python

	mkdir -p "$(dirname "$packages_file")"
	if ! installed_packages >"$packages_file"; then
		printf 'rebuild-python: cannot read the installed package list\n' >&2
		return 1
	fi
	brew install python3
	python="$(brew --prefix python3)/libexec/bin/python3"
	"$python" -m venv --clear "$VENV"
	"$VENV/bin/python3" -m pip install -r "$packages_file"
}

if [[ ${BASH_SOURCE[0]} == "$0" ]]; then
	main "${@}"
fi
