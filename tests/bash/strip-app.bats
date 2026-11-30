#!/usr/bin/env bats
#*****************************************************************************************
# strip-app.bats
#
# Tests for strip-app.sh, run on a pseudo-terminal against a fake app bundle with a stub
# osascript placed first on PATH so no real app is asked to quit
#
# Author   :  Gary Ash <gary.ash@icloud.com>
# Created  :  29-Nov-2026  9:33pm
# Modified :
#
# Copyright © 2026 By Gary Ash All rights reserved.
#*****************************************************************************************

SCRIPT="$BATS_TEST_DIRNAME/../../scripts/strip-app.sh"

@test "try_quit_running quits the running app on a single y with no Return" {
	# root would send the request through launchctl and sudo, past the osascript stub
	((EUID != 0)) || skip "must not run as root"
	local app="$BATS_TEST_TMPDIR/Fake.app" requests="$BATS_TEST_TMPDIR/osascript.log" log
	mkdir -p "$app/Contents" "$BATS_TEST_TMPDIR/bin"
	cat >"$app/Contents/Info.plist" <<-'EOF'
		<?xml version="1.0" encoding="UTF-8"?>
		<plist version="1.0">
		<dict>
			<key>CFBundleIdentifier</key>
			<string>invalid.geedbla.strip-app-test</string>
		</dict>
		</plist>
	EOF
	# the osascript stub only logs its arguments, so no real app is asked to quit
	printf -v log '%q' "$requests"
	cat >"$BATS_TEST_TMPDIR/bin/osascript" <<-EOF
		#!/usr/bin/env bash
		printf '%s\n' "\$*" >>$log
	EOF
	chmod +x "$BATS_TEST_TMPDIR/bin/osascript"
	: >"$requests"
	PATH="$BATS_TEST_TMPDIR/bin:$PATH"
	cat >"$BATS_TEST_TMPDIR/driver.sh" <<-'EOF'
		STRIP_APP_LIB_ONLY=1
		source "$1"
		try_quit_running "$2"
	EOF
	# expect gives the driver a controlling terminal, where the prompt is shown and answered;
	# closing it on a timeout hangs up the driver, so nothing is left running
	cat >"$BATS_TEST_TMPDIR/answer.exp" <<-'EOF'
		set timeout 5
		spawn -noecho bash {*}$argv
		expect {
			-ex "Quit it so it can be stripped?" {}
			timeout { puts "\nno prompt"; close; wait; exit 2 }
			eof { puts "\nexited before the prompt"; wait; exit 2 }
		}
		send "y"
		set timeout 3
		expect {
			eof {}
			timeout { puts "\nstill waiting after the answer"; close; wait; exit 1 }
		}
		exit [lindex [wait] 3]
	EOF

	# fd 3 is closed so a stuck driver cannot keep bats waiting
	run /usr/bin/timeout 15 /usr/bin/expect "$BATS_TEST_TMPDIR/answer.exp" \
		"$BATS_TEST_TMPDIR/driver.sh" "$SCRIPT" "$app" 3>&-

	echo "status: $status, quit requests: '$(cat "$requests")', terminal: $output"
	[ "$status" -eq 0 ]
	[ "$(cat "$requests")" = '-e tell application id "invalid.geedbla.strip-app-test" to quit' ]
}
