#!/usr/bin/env bash
set -euo pipefail
#*****************************************************************************************
# rebuild-ruby.sh
#
# Destroys the rbenv Ruby under /opt/venv/ruby and rebuilds it on the latest Ruby release
# with the gems that were installed
#
# Author   :  Gary Ash <gary.ash@icloud.com>
# Created  :  17-Dec-2026  4:26pm
# Modified :  17-Dec-2026  9:01pm
#
# Copyright © 2026 By Gary Ash All rights reserved.
#*****************************************************************************************

installed_gems() {
	gem list --local | awk '
		{
			name = $1
			versions = substr($0, index($0, "(") + 1)
			sub(/\)$/, "", versions)
			n = split(versions, v, ", ")
			for (i = 1; i <= n; i++) {
				if (v[i] !~ /^default: /) {
					print name
					break
				}
			}
		}'
}

latest_ruby_version() {
	rbenv install -l | grep -E '^[0-9]+\.[0-9]+\.[0-9]+$' | sort -V | tail -n 1
}

main() {
	local cache_dir="${XDG_CACHE_HOME:-$HOME/.cache}/rebuild-ruby"
	local gems_file="$cache_dir/gems.txt"
	local unfinished="$cache_dir/unfinished"
	local latest version

	brew upgrade ruby-build
	latest="$(latest_ruby_version)" || latest=""
	if [[ -z $latest ]]; then
		printf 'rebuild-ruby: no stable Ruby release found\n' >&2
		return 1
	fi
	mkdir -p "$cache_dir"
	# The marker means an earlier rebuild died after uninstalling Ruby, so keep its saved
	# list and add to it, and what is left of rbenv may not be able to list anything
	if [[ ! -e $unfinished ]]; then
		: >"$gems_file"
	fi
	# With no Ruby left in rbenv, gem is macOS's own and lists the wrong gems
	if [[ ! -e $unfinished || -n $(rbenv versions --bare) ]]; then
		if ! installed_gems >>"$gems_file" && [[ ! -e $unfinished ]]; then
			printf 'rebuild-ruby: cannot read the installed gem list\n' >&2
			return 1
		fi
	fi
	sort -u -o "$gems_file" "$gems_file"
	touch "$unfinished"
	while IFS= read -r version; do
		rbenv uninstall -f "$version"
	done < <(rbenv versions --bare)
	rbenv install "$latest"
	rbenv global "$latest"
	xargs gem install <"$gems_file"
	rbenv rehash
	rm "$unfinished"
}

if [[ ${BASH_SOURCE[0]} == "$0" ]]; then
	main "${@}"
fi
