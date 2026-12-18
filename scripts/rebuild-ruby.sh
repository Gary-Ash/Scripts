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
# Modified :  17-Dec-2026  5:03pm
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
	local gems_file="${XDG_CACHE_HOME:-$HOME/.cache}/rebuild-ruby/gems.txt"
	local latest version

	brew upgrade ruby-build
	latest="$(latest_ruby_version)" || latest=""
	if [[ -z $latest ]]; then
		printf 'rebuild-ruby: no stable Ruby release found\n' >&2
		return 1
	fi
	mkdir -p "$(dirname "$gems_file")"
	if ! installed_gems >"$gems_file"; then
		printf 'rebuild-ruby: cannot read the installed gem list\n' >&2
		return 1
	fi
	while IFS= read -r version; do
		rbenv uninstall -f "$version"
	done < <(rbenv versions --bare)
	rbenv install "$latest"
	rbenv global "$latest"
	xargs gem install <"$gems_file"
	rbenv rehash
}

if [[ ${BASH_SOURCE[0]} == "$0" ]]; then
	main "${@}"
fi
