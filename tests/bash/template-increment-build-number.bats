#!/usr/bin/env bats
#*****************************************************************************************
# template-increment-build-number.bats
#
# Tests for the build number script in the Xcode templates
#
# Author   :  Gary Ash <gary.ash@icloud.com>
# Created  :  22-Dec-2026 10:25pm
# Modified :  22-Dec-2026 10:40pm
#
# Copyright © 2026 By Gary Ash All rights reserved.
#*****************************************************************************************

SCRIPT="$BATS_TEST_DIRNAME/../../templates/Xcode/_Files/BuildEnv/increment-build-number.sh"

setup() {
	# keep the user's zsh startup files, which can change PATH, out of the test
	export HOME="$BATS_TEST_TMPDIR/home"

	# a project, in a folder with a space in its name, whose bundle holds only project.xcproj
	PROJECT="$BATS_TEST_TMPDIR/Demo Project"
	mkdir -p "$PROJECT/Demo.xcodeproj"
}

@test "a TestFlight build raises every whole build number in project.xcproj by one" {
	cat >"$PROJECT/Demo.xcodeproj/project.xcproj" <<'PROJECT_FILE'
{
  "buildSettings": {
    "CURRENT_PROJECT_VERSION": "1.0",
    "MARKETING_VERSION": "1.0",
  },
  "targets": [
    {
      "name": "Demo",
      "buildSettings": {
        "CURRENT_PROJECT_VERSION": "9",
      },
    },
    {
      "name": "DemoTests",
      "buildSettings": {
        "CURRENT_PROJECT_VERSION": "9",
      },
    },
  ],
}
PROJECT_FILE

	# only the system directories, so the script can't come to need a Homebrew tool
	run env PATH="/usr/bin:/bin:/usr/sbin:/sbin" CONFIGURATION="TestFlight" \
		PROJECT_FILE_PATH="$PROJECT/Demo.xcodeproj" zsh "$SCRIPT"

	echo "exit status: expected 0, got $status, with output: $output"
	diff - "$PROJECT/Demo.xcodeproj/project.xcproj" <<'EXPECTED'
{
  "buildSettings": {
    "CURRENT_PROJECT_VERSION": "1.0",
    "MARKETING_VERSION": "1.0",
  },
  "targets": [
    {
      "name": "Demo",
      "buildSettings": {
        "CURRENT_PROJECT_VERSION": "10",
      },
    },
    {
      "name": "DemoTests",
      "buildSettings": {
        "CURRENT_PROJECT_VERSION": "10",
      },
    },
  ],
}
EXPECTED
	[ "$status" -eq 0 ]
}
