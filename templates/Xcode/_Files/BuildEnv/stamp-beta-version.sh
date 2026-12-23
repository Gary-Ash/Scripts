#!/usr/bin/env zsh
#*****************************************************************************************
# stamp-beta-version.sh
#
# This script is meant to be run during the app build process, it make copy of the app's
# icon resources and then modifies the app icon to include a Beta stamp and version numbers
#
# Author   :  Gary Ash <gary.ash@icloud.com>
# Created  :   1-Sep-2026  4:42pm
# Modified :  22-Dec-2026 11:34pm
#
# Copyright © 2026 By Gary Ash All rights reserved.
#*****************************************************************************************

if [[ ${CONFIGURATION} != "TestFlight" ]]; then
	exit 0
fi

buildInformation="text 0,0 \'v${MARKETING_VERSION} Build ${CURRENT_PROJECT_VERSION}\'"
stampFont="/System/Library/Fonts/Supplemental/Courier New Bold.ttf"

#*****************************************************************************************
#  make sure the PATH includes Home Brew so that we can access the ImageMagick tools
#*****************************************************************************************
if [ -f "/opt/homebrew/bin/brew" ]; then
	export PATH="/opt/homebrew/bin:/opt/homebrew/sbin:$PATH"
elif [ -f "/usr/local/bin/brew" ]; then
	export PATH="/usr/local/bin:$PATH"
fi

if ! command -v magick &>/dev/null; then
	brew install imagemagick
fi

#*****************************************************************************************
#  find the app icon graphics and make backups
#*****************************************************************************************
appIconDir=$(find "${SRCROOT}/" -type d -name "AppIcon.appiconset" -print)
tvOSappIconDir=$(find "${SRCROOT}/" -type d -name "Brand Assets.brandassets" -print)

if [[ -n $appIconDir ]]; then
	mkdir -p "${TMPDIR}/${PROJECT_NAME}"
	if [[ -d "${TMPDIR}/${PROJECT_NAME}/AppIcon.appiconset" ]]; then
		# an interrupted build left the originals here and stamped icons in the project
		rm -rf "${appIconDir}"
		cp -rf "${TMPDIR}/${PROJECT_NAME}/AppIcon.appiconset" "${appIconDir}"
	else
		cp -rf "${appIconDir}" "${TMPDIR}/${PROJECT_NAME}/AppIcon.appiconset"
	fi
fi

if [[ -n ${tvOSappIconDir} ]]; then
	mkdir -p "${TMPDIR}/${PROJECT_NAME}"
	if [[ -d "${TMPDIR}/${PROJECT_NAME}/Brand Assets.brandassets" ]]; then
		rm -rf "${tvOSappIconDir}"
		cp -rf "${TMPDIR}/${PROJECT_NAME}/Brand Assets.brandassets" "${tvOSappIconDir}"
	else
		cp -rf "${tvOSappIconDir}" "${TMPDIR}/${PROJECT_NAME}/Brand Assets.brandassets"
	fi
fi

#*****************************************************************************************
#  add the Beta flag, version, and build information to the icons listed on standard input
#*****************************************************************************************
stampIcons() {
	while IFS= read -r file; do
		dimHeight=$(magick identify -format "%h" "${file}")

		betaPoint=$((72 * dimHeight / 1024))
		buildPoint=$((35 * dimHeight / 1024))
		betaX=$((80 * dimHeight / 1024))
		betaY=$((200 * dimHeight / 1024))

		echo "${file} rotate -25 text ${betaX},${betaY} ' Beta '"

		magick "${file}" \
			-font "${stampFont}" -fill white -pointsize ${betaPoint} -undercolor red \
			-draw "rotate -25 text ${betaX},${betaY} ' Beta '" \
			-font "${stampFont}" -fill white -pointsize ${buildPoint} -undercolor lightgrey \
			-fill white -gravity south -draw "${buildInformation}" "${file}" || {
				echo "error: could not stamp the icon ${file}"
				exit 1
			}
	done
}

# /bin/sh runs stampIcons in a subshell, so its exit doesn't end the script
find "$appIconDir" -name "*.png" -type f -print | stampIcons || exit 1

#*****************************************************************************************
#  if there are tvOS assets stamp their front layers and top shelf images
#*****************************************************************************************
if [[ -n ${tvOSappIconDir} ]]; then
	find "$tvOSappIconDir/App Icon - App Store.imagestack/Front.imagestacklayer" \
		"$tvOSappIconDir/App Icon.imagestack/Front.imagestacklayer" \
		"$tvOSappIconDir/Top Shelf Image Wide.imageset" \
		"$tvOSappIconDir/Top Shelf Image.imageset" \
		-name "*.png" -type f -print | stampIcons || exit 1
fi
