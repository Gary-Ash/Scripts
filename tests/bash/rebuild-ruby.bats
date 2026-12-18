#!/usr/bin/env bats
#*****************************************************************************************
# rebuild-ruby.bats
#
# Tests for rebuild-ruby.sh, run against stub rbenv, gem, and brew commands placed first on
# PATH so the real Ruby is never touched
#
# Author   :  Gary Ash <gary.ash@icloud.com>
# Created  :  17-Dec-2026  4:26pm
# Modified :  17-Dec-2026  9:05pm
#
# Copyright © 2026 By Gary Ash All rights reserved.
#*****************************************************************************************

SCRIPT="$BATS_TEST_DIRNAME/../../scripts/rebuild-ruby.sh"

setup() {
	# shellcheck source=/dev/null
	source "$SCRIPT"
	mkdir -p "$BATS_TEST_TMPDIR/bin"
	PATH="$BATS_TEST_TMPDIR/bin:$PATH"
	export XDG_CACHE_HOME="$BATS_TEST_TMPDIR/cache"
	logged_stub brew </dev/null
}

# writes stdin to an executable stub named $1 in $BATS_TEST_TMPDIR/bin
stub() {
	cat >"$BATS_TEST_TMPDIR/bin/$1"
	chmod +x "$BATS_TEST_TMPDIR/bin/$1"
}

# writes a stub named $1 that appends "<name> <args>" to $BATS_TEST_TMPDIR/calls, then runs stdin
logged_stub() {
	{
		cat <<-'EOF'
			#!/usr/bin/env bash
			printf '%s %s\n' "$(basename "$0")" "$*" >>"$BATS_TEST_TMPDIR/calls"
		EOF
		cat
	} | stub "$1"
}

# counts logged calls that uninstall or install a Ruby, switch the global Ruby, or install gems
destructive_call_count() {
	grep -v -x 'rbenv install -l' "$BATS_TEST_TMPDIR/calls" | grep -c -E '^(rbenv (uninstall|install|global)|gem install)'
}

# runs main in a child bash, so a failing step aborts it as it does in real use
run_main_with_errexit() {
	run bash -c 'source "$1"; main' _ "$SCRIPT"
}

# runs main with the flag file $1 in $BATS_TEST_TMPDIR, which makes a stub fail, then removes the
# flag and reruns main; only the rerun is left in calls
fail_main_then_rerun() {
	touch "$BATS_TEST_TMPDIR/$1"
	run_main_with_errexit
	[ "$status" -ne 0 ]

	rm "$BATS_TEST_TMPDIR/$1" "$BATS_TEST_TMPDIR/calls"
	run_main_with_errexit
	[ "$status" -eq 0 ]
}

@test "installed_gems skips gems installed only as default gems" {
	stub gem <<-'EOF'
		#!/usr/bin/env bash
		if [[ "$1" == list ]]; then
			printf '%s\n' 'bundler (default: 4.1.2)' 'date (3.7.0, default: 3.5.1)' \
				'did_you_mean (default: 2.0.0)' 'rubocop (1.80.0)'
		fi
	EOF

	run installed_gems

	[ "$status" -eq 0 ]
	[ "$output" = $'date\nrubocop' ]
}

@test "latest_ruby_version picks the newest stable release from rbenv install -l" {
	stub rbenv <<-'EOF'
		#!/usr/bin/env bash
		if [[ "$1" == install && "$2" == -l ]]; then
			printf '%s\n' 3.3.14 4.0.10 4.1.0-preview1 3.4.13 4.0.9 jruby-10.1.3.1 \
				mruby-4.0.0 picoruby-4.2.0 truffleruby-40.1.1 truffleruby+graalvm-40.1.1
		fi
	EOF

	run latest_ruby_version

	[ "$status" -eq 0 ]
	[ "$output" = 4.0.10 ]
}

@test "main replaces every installed Ruby with the latest release and reinstalls the saved gems" {
	logged_stub rbenv <<-'EOF'
		if [[ "$1" == versions && "$2" == --bare ]]; then
			printf '%s\n' 3.4.1 4.0.7
		elif [[ "$1" == install && "$2" == -l ]]; then
			printf '%s\n' 4.0.7 4.0.10 jruby-10.1.3.1
		fi
	EOF
	logged_stub gem <<-'EOF'
		if [[ "$1" == list ]]; then
			printf '%s\n' 'bundler (default: 4.1.2)' 'date (3.7.0, default: 3.5.1)' 'rubocop (1.80.0)'
		fi
	EOF

	run main

	[ "$status" -eq 0 ]
	[ "$(grep -v -E '^(rbenv versions|rbenv install -l|gem list)' "$BATS_TEST_TMPDIR/calls")" = $'brew upgrade ruby-build\nrbenv uninstall -f 3.4.1\nrbenv uninstall -f 4.0.7\nrbenv install 4.0.10\nrbenv global 4.0.10\ngem install date rubocop\nrbenv rehash' ]
	[ "$(cat "$XDG_CACHE_HOME/rebuild-ruby/gems.txt")" = $'date\nrubocop' ]
	[ "$(grep -n -m 1 '^gem list' "$BATS_TEST_TMPDIR/calls" | cut -d : -f 1)" -lt "$(grep -n -m 1 '^rbenv uninstall' "$BATS_TEST_TMPDIR/calls" | cut -d : -f 1)" ]
}

@test "main stops before uninstalling anything when rbenv lists no stable Ruby release" {
	logged_stub rbenv <<-'EOF'
		if [[ "$1" == versions && "$2" == --bare ]]; then
			printf '%s\n' 3.4.1
		elif [[ "$1" == install && "$2" == -l ]]; then
			printf '%s\n' 4.1.0-preview1 jruby-10.1.3.1
		fi
	EOF
	logged_stub gem <<-'EOF'
		if [[ "$1" == list ]]; then
			printf '%s\n' 'rubocop (1.80.0)'
		fi
	EOF

	run main

	[ "$status" -ne 0 ]
	[[ $output == *"no stable Ruby"* ]]
	[ "$(destructive_call_count)" -eq 0 ]
}

@test "main stops before uninstalling anything when the gem list cannot be read" {
	logged_stub rbenv <<-'EOF'
		if [[ "$1" == versions && "$2" == --bare ]]; then
			printf '%s\n' 4.0.7
		elif [[ "$1" == install && "$2" == -l ]]; then
			printf '%s\n' 4.0.7 4.0.10
		fi
	EOF
	logged_stub gem <<-'EOF'
		if [[ "$1" == list ]]; then
			printf '%s\n' 'ERROR:  While executing gem ... (Gem::Exception)' >&2
			exit 1
		fi
	EOF

	run main

	[ "$status" -ne 0 ]
	[ "$(destructive_call_count)" -eq 0 ]
}

@test "main reinstalls the gems saved before a failed gem install when rerun" {
	logged_stub rbenv <<-'EOF'
		if [[ "$1" == versions && "$2" == --bare ]]; then
			printf '%s\n' 4.0.7
		elif [[ "$1" == install && "$2" == -l ]]; then
			printf '%s\n' 4.0.7 4.0.10
		fi
	EOF
	logged_stub gem <<-'EOF'
		if [[ "$1" == list && -e "$BATS_TEST_TMPDIR/gem-install-fails" ]]; then
			printf '%s\n' 'bundler (default: 4.1.2)' 'date (3.7.0, default: 3.5.1)' 'rubocop (1.80.0)'
		elif [[ "$1" == list ]]; then
			printf '%s\n' 'bundler (default: 4.1.2)' 'rake (13.3.1)'
		elif [[ "$1" == install && -e "$BATS_TEST_TMPDIR/gem-install-fails" ]]; then
			exit 1
		fi
	EOF

	fail_main_then_rerun gem-install-fails

	[ "$(cat "$XDG_CACHE_HOME/rebuild-ruby/gems.txt")" = $'date\nrake\nrubocop' ]
	grep -q -x 'gem install date rake rubocop' "$BATS_TEST_TMPDIR/calls"
}

@test "main reinstalls only the saved gems when rerun with no Ruby left in rbenv" {
	logged_stub rbenv <<-'EOF'
		if [[ "$1" == versions && -e "$BATS_TEST_TMPDIR/ruby-install-fails" ]]; then
			printf '%s\n' 4.0.7
		elif [[ "$1" == install && "$2" == -l ]]; then
			printf '%s\n' 4.0.7 4.0.10
		elif [[ "$1" == install && -e "$BATS_TEST_TMPDIR/ruby-install-fails" ]]; then
			exit 1
		fi
	EOF
	# with no Ruby left in rbenv, gem is macOS's own and lists macOS's gems
	logged_stub gem <<-'EOF'
		if [[ "$1" == list && -e "$BATS_TEST_TMPDIR/ruby-install-fails" ]]; then
			printf '%s\n' 'date (3.7.0, default: 3.5.1)' 'rubocop (1.80.0)'
		elif [[ "$1" == list ]]; then
			printf '%s\n' 'nokogiri (1.13.8)' 'sqlite3 (1.3.13)'
		fi
	EOF

	fail_main_then_rerun ruby-install-fails

	[ "$(cat "$XDG_CACHE_HOME/rebuild-ruby/gems.txt")" = $'date\nrubocop' ]
	grep -q -x 'gem install date rubocop' "$BATS_TEST_TMPDIR/calls"
}

@test "main reinstalls the saved gems when rerun after a failed uninstall left the gem list unreadable" {
	logged_stub rbenv <<-'EOF'
		if [[ "$1" == versions && -e "$BATS_TEST_TMPDIR/uninstall-fails" ]]; then
			printf '%s\n' 3.4.1 4.0.7
		elif [[ "$1" == versions ]]; then
			printf '%s\n' 4.0.7
		elif [[ "$1" == install && "$2" == -l ]]; then
			printf '%s\n' 4.0.7 4.0.10
		elif [[ "$*" == 'uninstall -f 4.0.7' && -e "$BATS_TEST_TMPDIR/uninstall-fails" ]]; then
			exit 1
		fi
	EOF
	# with the global Ruby gone but another still in rbenv, the gem shim fails
	logged_stub gem <<-'EOF'
		if [[ "$1" == list && -e "$BATS_TEST_TMPDIR/uninstall-fails" ]]; then
			printf '%s\n' 'date (3.7.0, default: 3.5.1)' 'rubocop (1.80.0)'
		elif [[ "$1" == list ]]; then
			printf '%s\n' "rbenv: version '3.4.1' is not installed" >&2
			exit 1
		fi
	EOF

	fail_main_then_rerun uninstall-fails

	[ "$(cat "$XDG_CACHE_HOME/rebuild-ruby/gems.txt")" = $'date\nrubocop' ]
	grep -q -x 'gem install date rubocop' "$BATS_TEST_TMPDIR/calls"
}
