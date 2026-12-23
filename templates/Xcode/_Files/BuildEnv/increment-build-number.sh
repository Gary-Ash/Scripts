#!/usr/bin/env zsh
#*****************************************************************************************
# increment-build-number.sh
#
# This script increments macOS/iOS build number in the project Info.plist
#
# Author   :  Gary Ash <gary.ash@icloud.com>
# Created  :   1-Sep-2026  4:42pm
# Modified :  22-Dec-2026 10:25pm
#
# Copyright © 2026 By Gary Ash All rights reserved.
#*****************************************************************************************

if [[ ${CONFIGURATION} == "Release" || ${CONFIGURATION} == "TestFlight" ]]; then
	perl -pi -e 's/("CURRENT_PROJECT_VERSION": ")([0-9]+)(?=")/$1 . ($2 + 1)/e' "${PROJECT_FILE_PATH}/project.xcproj"
fi
