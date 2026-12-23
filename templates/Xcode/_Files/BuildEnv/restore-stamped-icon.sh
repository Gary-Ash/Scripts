#!/usr/bin/env zsh
#*****************************************************************************************
# restore-stamped-icon.sh
#
#  This script will restore the copy of the app's original icon resources
#
# Author   :  Gary Ash <gary.ash@icloud.com>
# Created  :   1-Sep-2026  4:42pm
# Modified :  22-Dec-2026 10:46pm
#
# Copyright © 2026 By Gary Ash All rights reserved.
#*****************************************************************************************
if [[ ${CONFIGURATION} == "TestFlight" ]]; then
	appIconDir=$(find "${SRCROOT}/" -type d -name "AppIcon.appiconset" -print)
	tvOSappIconDir=$(find "${SRCROOT}" -type d -name "Brand Assets.brandassets" -print)

	if [[ -d "${TMPDIR}/${PROJECT_NAME}/AppIcon.appiconset" ]]; then
		rm -rf "${appIconDir}"
		cp -rf "${TMPDIR}/${PROJECT_NAME}/AppIcon.appiconset" "${appIconDir}" && rm -rf "${TMPDIR}/${PROJECT_NAME}/AppIcon.appiconset"
	fi

	if [[ -d "${TMPDIR}/${PROJECT_NAME}/Brand Assets.brandassets" ]]; then
		rm -rf "${tvOSappIconDir}"
		cp -rf "${TMPDIR}/${PROJECT_NAME}/Brand Assets.brandassets" "${tvOSappIconDir}" && rm -rf "${TMPDIR}/${PROJECT_NAME}/Brand Assets.brandassets"
	fi

fi
