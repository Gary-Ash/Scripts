#!/usr/bin/env bats
#*****************************************************************************************
# template-export-github-secrets.bats
#
# Tests for the export-github-secrets.sh that every generated Xcode project gets, with
# GitHub and the login keychain replaced by stubs
#
# Author   :  Gary Ash <gary.ash@icloud.com>
# Created  :  22-Dec-2026  8:31pm
# Modified :
#
# Copyright © 2026 By Gary Ash All rights reserved.
#*****************************************************************************************

SCRIPT="$BATS_TEST_DIRNAME/../../templates/Xcode/_Files/BuildEnv/export-github-secrets.sh"

setup() {
	# the script reads keys from HOME and writes the certificate to TMPDIR
	export HOME="$BATS_TEST_TMPDIR/home"
	export TMPDIR="$BATS_TEST_TMPDIR/tmp"
	mkdir -p "$HOME/private_keys" "$TMPDIR"
	echo "dummy key" >"$HOME/private_keys/AuthKey_TESTKEY123.p8"

	# stand-ins for GitHub and the login keychain, which the script must never reach
	BIN="$BATS_TEST_TMPDIR/bin"
	mkdir -p "$BIN"

	cat >"$BIN/gh" <<'STUB'
#!/usr/bin/env bash
case "$1 $2" in
"auth status") ;;
"repo view")
	echo "acme/demo"
	;;
"secret set")
	cat >/dev/null
	;;
*)
	exit 1
	;;
esac
STUB
	cat >"$BIN/security" <<'STUB'
#!/usr/bin/env bash
case "$1" in
find-identity)
	echo '  1) ABC "Apple Distribution: Acme Tools (TEAM123456)"'
	;;
export)
	while [[ $1 != "-o" ]]; do shift; done
	echo "dummy certificate" >"$2"
	;;
*)
	exit 1
	;;
esac
STUB
	chmod +x "$BIN/gh" "$BIN/security"
}

@test "the bundle ID and team ID are taken from a project holding only project.xcproj" {
	mkdir -p "$BATS_TEST_TMPDIR/project/BuildEnv" "$BATS_TEST_TMPDIR/project/Demo.xcodeproj"
	cp "$SCRIPT" "$BATS_TEST_TMPDIR/project/BuildEnv/"
	cat >"$BATS_TEST_TMPDIR/project/Demo.xcodeproj/project.xcproj" <<'PROJECT'
{
  "targets": [
    {
      "build-settings": {
        "DEVELOPMENT_TEAM": "TEAM123456",
        "PRODUCT_BUNDLE_IDENTIFIER": "com.acmetools.Demo",
      },
    },
  ],
}
PROJECT

	# the empty line on stdin skips the Issuer ID prompt
	run env PATH="$BIN:/usr/bin:/bin:/usr/sbin:/sbin" \
		bash "$BATS_TEST_TMPDIR/project/BuildEnv/export-github-secrets.sh" <<<""

	echo "$output"
	diff - <(grep -E '^(Bundle|Team) ID:' <<<"$output") <<'EXPECTED'
Bundle ID: com.acmetools.Demo
Team ID:   TEAM123456
EXPECTED
	[ "$status" -eq 0 ]
}
