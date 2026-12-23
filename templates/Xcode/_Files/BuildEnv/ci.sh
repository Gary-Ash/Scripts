#!/usr/bin/env zsh
#*****************************************************************************************
# ci.sh
#
# This script will run iOS and/or macOS tests on GitHub check in
#
# Author   :  Gary Ash <gary.ash@icloud.com>
# Created  :   1-Sep-2026  4:42pm
# Modified :  22-Dec-2026 10:29pm
#
# Copyright © 2026 By Gary Ash All rights reserved.
#*****************************************************************************************

#*****************************************************************************************
# routine to get the value of one of the project's build settings
#*****************************************************************************************
getBuildSetting() {
	jq -r --arg name "$1" '.[0].buildSettings[$name]' <<<"${BuildSettings}"
}

#*****************************************************************************************
# routine to get the macOS build target and compare it against the macOS version of the
# Github action runner
#*****************************************************************************************
getMacVersion() {
	machineVersion="$(sw_vers -productVersion)"
	buildTarget=$(getBuildSetting MACOSX_DEPLOYMENT_TARGET)

	if [[ "$(printf '%s\n' "$buildTarget" "$machineVersion" | sort -V | head -1)" == "$buildTarget" ]]; then
		echo "good"
	else
		echo "no good"
	fi
}

#*****************************************************************************************
# script main-line
#*****************************************************************************************
ProjectFile="$(find . -name '*.xcworkspace' -depth 1)" 2>/dev/null
if [[ -z $ProjectFile ]]; then
	ProjectFile="$(find . -name '*.xcodeproj' -depth 1)" 2>/dev/null
fi

Scheme="$(xcodebuild -list -json | jq -r '.project.schemes[0]')" 2>/dev/null
Simulator=$(xcrun xctrace list devices 2>&1 | sed -n '/^== Simulators/,$p' | grep -oE 'iPhone.*?[^\(]+' | head -1 | awk '{$1=$1;print}' | sed -e "s/ Simulator$//" 2>/dev/null)

if [[ $ProjectFile =~ .*\.xcworkspace$ ]]; then
	ProjectFlag="-workspace"
else
	ProjectFlag="-project"
fi

BuildSettings=$(xcodebuild -showBuildSettings -json "${ProjectFlag}" "${ProjectFile}" -scheme "${Scheme}")
Platforms=$(getBuildSetting SUPPORTED_PLATFORMS)
if [[ -z $Platforms || $Platforms == "null" ]]; then
	echo "Unable to get the project settings" >&2
	exit 1
fi

Failed=0
Tested=0

if [[ $Platforms =~ iphonesimulator ]]; then
	destination="platform=iOS Simulator,name=${Simulator}"
	Tested=1
	xcodebuild build-for-testing -quiet "${ProjectFlag}" "${ProjectFile}" -scheme "${Scheme}" -destination "${destination}" || Failed=1
	xcodebuild test-without-building -quiet "${ProjectFlag}" "${ProjectFile}" -scheme "${Scheme}" -destination "${destination}" || Failed=1
fi

if [[ $Platforms =~ macosx ]]; then
	good=$(getMacVersion)
	if [[ $good == "good" ]]; then
		destination="platform=macOS"
		Tested=1
		xcodebuild build-for-testing -quiet "${ProjectFlag}" "${ProjectFile}" -scheme "${Scheme}" -destination "${destination}" || Failed=1
		xcodebuild test-without-building -quiet "${ProjectFlag}" "${ProjectFile}" -scheme "${Scheme}" -destination "${destination}" || Failed=1
	fi
fi

if [[ $Tested == 0 ]]; then
	echo "No tests were run: this macOS can't test any platform the project supports" >&2
	exit 1
fi

exit "${Failed}"
