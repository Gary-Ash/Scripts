#!/usr/bin/env bats
#*****************************************************************************************
# template-beta-icons.bats
#
# Tests for the beta icon scripts in the Xcode templates
#
# Author   :  Gary Ash <gary.ash@icloud.com>
# Created  :  22-Dec-2026 10:46pm
# Modified :  22-Dec-2026 11:34pm
#
# Copyright © 2026 By Gary Ash All rights reserved.
#*****************************************************************************************

BUILD_ENV="$BATS_TEST_DIRNAME/../../templates/Xcode/_Files/BuildEnv"

setup() {
	# keep the user's zsh startup files, which can change PATH, out of the test
	export HOME="$BATS_TEST_TMPDIR/home"

	# a project in a folder with a space in its name, and the folder its icon backups go under
	ASSETS="$BATS_TEST_TMPDIR/Demo Project/Resources/Assets.xcassets"
	TEMP="$BATS_TEST_TMPDIR/tmp"
	mkdir -p "$HOME" "$TEMP" "$ASSETS/AppIcon.appiconset" "$ASSETS/Brand Assets.brandassets"
}

leave_stamped_icons_with_backups() {
	# the project and its backups as a beta build leaves them before the icons are restored
	local file="$1" icons
	for icons in "AppIcon.appiconset" "Brand Assets.brandassets"; do
		mkdir -p "$TEMP/Demo/$icons"
		echo "stamped" >"$ASSETS/$icons/$file"
		echo "original" >"$TEMP/Demo/$icons/$file"
	done
}

run_stamp() {
	# the script installs ImageMagick when it finds no magick command, so a stub that does
	# nothing stands in where it is not installed. Xcode runs the script with /bin/sh, so the
	# tests do too
	mkdir -p "$BATS_TEST_TMPDIR/bin"
	printf '#!/bin/sh\n' >"$BATS_TEST_TMPDIR/bin/magick"
	chmod +x "$BATS_TEST_TMPDIR/bin/magick"

	run env PATH="$BATS_TEST_TMPDIR/bin:/usr/bin:/bin:/usr/sbin:/sbin" \
		CONFIGURATION="TestFlight" SRCROOT="$BATS_TEST_TMPDIR/Demo Project" \
		PROJECT_NAME="Demo" TMPDIR="$TEMP" MARKETING_VERSION="1.0" \
		CURRENT_PROJECT_VERSION="2" /bin/sh "$BUILD_ENV/stamp-beta-version.sh" </dev/null
}

expect_original() {
	local label="$1" file="$2" content
	content="$(cat "$file")"
	echo "$label: expected original, got $content"
	[ "$content" = "original" ]
}

expect_color() {
	# color matches turn white and everything else black, so the brightest value is 1 or 0
	local label="$1" color="$2" file="$3" found
	found="$("$MAGICK" "$file" -alpha off -fuzz 5% -fill black +opaque "$color" \
		-fill white +opaque black -format '%[fx:maxima]' info:)"
	echo "$label: expected $color pixels (1), got $found"
	[ "$found" = "1" ]
}

require_magick() {
	MAGICK="/opt/homebrew/bin/magick"
	[ -x "$MAGICK" ] || MAGICK="/usr/local/bin/magick"
	[ -x "$MAGICK" ] || skip "ImageMagick is not installed"
}

make_blue_image() {
	local size="$1" file="$2"
	mkdir -p "$(dirname "$file")"
	"$MAGICK" -size "$size" xc:blue "$file"
}

beta_corner() {
	# a checksum of the pixels in the top left corner, where the beta label goes
	"$MAGICK" "$1" -alpha off -crop 256x128+0+0 +repage -format '%#' info:
}

expect_labels_like_app_icon() {
	local label="$1" file="$2" expected actual
	expect_color "$label beta label background" "red" "$file"
	expect_color "$label build label background" "lightgrey" "$file"

	expected="$(beta_corner "$ASSETS/AppIcon.appiconset/icon.png")"
	actual="$(beta_corner "$file")"
	echo "$label beta label pixels: expected $expected as on the app icon, got $actual"
	[ "$actual" = "$expected" ]
}

make_blue_app_and_tvos_icons() {
	# a fresh set of good images, with no backups for the script to put back over them
	local brand="$ASSETS/Brand Assets.brandassets"
	rm -rf "$TEMP/Demo"
	make_blue_image 256x256 "$ASSETS/AppIcon.appiconset/icon.png"
	make_blue_image 512x256 "$brand/App Icon - App Store.imagestack/Front.imagestacklayer/Content.imageset/Front.png"
	make_blue_image 512x256 "$brand/App Icon.imagestack/Front.imagestacklayer/Content.imageset/Front.png"
	make_blue_image 512x256 "$brand/Top Shelf Image Wide.imageset/Wide.png"
	make_blue_image 512x256 "$brand/Top Shelf Image.imageset/Shelf.png"
}

expect_build_error_naming() {
	# Xcode shows output lines that start with "error: " as build errors
	local label="$1" file="$2" errors
	echo "$label exit status: expected not 0, got $status, with output: $output"
	[ "$status" -ne 0 ]

	errors="$(printf '%s\n' "$output" | grep '^error: ' || true)"
	echo "$label error lines: expected one naming $file, got $errors"
	printf '%s\n' "$errors" | grep -qF "$file"
}

@test "restoring the stamped icons uses up their backups" {
	leave_stamped_icons_with_backups "icon.png"

	run env CONFIGURATION="TestFlight" SRCROOT="$BATS_TEST_TMPDIR/Demo Project" \
		PROJECT_NAME="Demo" TMPDIR="$TEMP" zsh "$BUILD_ENV/restore-stamped-icon.sh"

	echo "exit status: expected 0, got $status, with output: $output"
	[ "$status" -eq 0 ]

	expect_original "app icon" "$ASSETS/AppIcon.appiconset/icon.png"
	expect_original "brand icon" "$ASSETS/Brand Assets.brandassets/icon.png"

	backups="$(find "$TEMP" -name "*.appiconset" -o -name "*.brandassets")"
	echo "backups left: expected none, got $backups"
	[ -z "$backups" ]
}

@test "stamping a project without tvOS icons succeeds" {
	rmdir "$ASSETS/Brand Assets.brandassets"
	echo "{}" >"$ASSETS/AppIcon.appiconset/Contents.json"

	run_stamp

	echo "exit status: expected 0, got $status, with output: $output"
	[ "$status" -eq 0 ]
}

@test "stamping starts from the original icons an interrupted build left in the backups" {
	leave_stamped_icons_with_backups "Contents.json"

	run_stamp

	echo "exit status: expected 0, got $status, with output: $output"
	[ "$status" -eq 0 ]

	expect_original "app icon" "$ASSETS/AppIcon.appiconset/Contents.json"
	expect_original "brand icon" "$ASSETS/Brand Assets.brandassets/Contents.json"
	expect_original "app icon backup" "$TEMP/Demo/AppIcon.appiconset/Contents.json"
	expect_original "brand icon backup" "$TEMP/Demo/Brand Assets.brandassets/Contents.json"

	nested="$(find "$TEMP/Demo" -mindepth 2 \( -name "*.appiconset" -o -name "*.brandassets" \))"
	echo "nested backups: expected none, got $nested"
	[ -z "$nested" ]
}

@test "stamping puts the beta and build labels on the app icon" {
	require_magick

	rmdir "$ASSETS/Brand Assets.brandassets"
	make_blue_image 256x256 "$ASSETS/AppIcon.appiconset/icon.png"

	run_stamp

	echo "exit status: expected 0, got $status, with output: $output"
	[ "$status" -eq 0 ]

	expect_color "beta label background" "red" "$ASSETS/AppIcon.appiconset/icon.png"
	expect_color "build label background" "lightgrey" "$ASSETS/AppIcon.appiconset/icon.png"
}

@test "stamping labels the tvOS front layers and top shelf images like the app icon" {
	require_magick

	brand="$ASSETS/Brand Assets.brandassets"
	store_front="$brand/App Icon - App Store.imagestack/Front.imagestacklayer/Content.imageset/Front.png"
	icon_front="$brand/App Icon.imagestack/Front.imagestacklayer/Content.imageset/Front.png"
	icon_back="$brand/App Icon.imagestack/Back.imagestacklayer/Content.imageset/Back.png"
	shelf_wide="$brand/Top Shelf Image Wide.imageset/Wide.png"
	shelf="$brand/Top Shelf Image.imageset/Shelf.png"

	make_blue_image 256x256 "$ASSETS/AppIcon.appiconset/icon.png"
	make_blue_image 512x256 "$store_front"
	make_blue_image 512x256 "$icon_front"
	make_blue_image 512x256 "$icon_back"
	make_blue_image 512x256 "$shelf_wide"
	make_blue_image 512x256 "$shelf"
	back_before="$(cksum <"$icon_back")"

	run_stamp

	echo "exit status: expected 0, got $status, with output: $output"
	[ "$status" -eq 0 ]

	expect_labels_like_app_icon "App Store front layer" "$store_front"
	expect_labels_like_app_icon "app icon front layer" "$icon_front"
	expect_labels_like_app_icon "wide top shelf image" "$shelf_wide"
	expect_labels_like_app_icon "top shelf image" "$shelf"

	back_after="$(cksum <"$icon_back")"
	echo "app icon back layer checksum: expected $back_before, got $back_after"
	[ "$back_after" = "$back_before" ]
}

@test "stamping fails the build and names the icon that can't be stamped" {
	require_magick

	app_icon="AppIcon.appiconset/icon.png"
	store_front="Brand Assets.brandassets/App Icon - App Store.imagestack/Front.imagestacklayer/Content.imageset/Front.png"

	make_blue_app_and_tvos_icons
	echo "not a PNG" >"$ASSETS/$app_icon"
	run_stamp
	expect_build_error_naming "app icon" "$app_icon"

	# the images stamped after this one are good, so the last status alone hides the failure
	make_blue_app_and_tvos_icons
	echo "not a PNG" >"$ASSETS/$store_front"
	run_stamp
	expect_build_error_naming "App Store front layer" "$store_front"
}

@test "the templates stamp the icons before Xcode compiles them into the app" {
	# Xcode compiles the asset catalog together with the compile-sources phase. For each target
	# that stamps its icons, list the phases of each pair in the order the project runs them
	run python3 - "$BATS_TEST_DIRNAME/../../templates/Xcode" <<'PYTHON'
import json
import pathlib
import re
import sys

STAMP = "Stamp Icon of Beta Builds"
PAIRS = [(STAMP, "compile-sources"), ("resources", "Restore Icon")]

for project in ["2DGame", "AppKitProject", "MultiPlatform", "UIKitProject"]:
    path = pathlib.Path(sys.argv[1], project, f"{project}.xcodeproj", "project.xcproj")
    # drop the trailing commas, which JSON does not allow, but keep the strings as they are
    text = re.sub(
        r'("(?:\\.|[^"\\])*")|,(?=\s*[\]}])',
        lambda match: match[1] or "",
        path.read_text(encoding="utf-8"),
    )
    for target in json.loads(text)["targets"]:
        phases = [
            phase if isinstance(phase, str) else phase.get("name", phase.get("kind"))
            for phase in target.get("build-phases", [])
        ]
        if STAMP in phases:
            for pair in PAIRS:
                order = ", ".join(phase for phase in phases if phase in pair)
                print(f"{target['name']}: {order}")
PYTHON

	echo "exit status: expected 0, got $status"
	[ "$status" -eq 0 ]

	expected="2DGame iOS: Stamp Icon of Beta Builds, compile-sources
2DGame iOS: resources, Restore Icon
2DGame tvOS: Stamp Icon of Beta Builds, compile-sources
2DGame tvOS: resources, Restore Icon
2DGame macOS: Stamp Icon of Beta Builds, compile-sources
2DGame macOS: resources, Restore Icon
AppKitProject: Stamp Icon of Beta Builds, compile-sources
AppKitProject: resources, Restore Icon
MultiPlatform: Stamp Icon of Beta Builds, compile-sources
MultiPlatform: resources, Restore Icon
UIKitProject: Stamp Icon of Beta Builds, compile-sources
UIKitProject: resources, Restore Icon"
	printf 'phase order, expected:\n%s\nphase order, actual:\n%s\n' "$expected" "$output"
	[ "$output" = "$expected" ]
}
