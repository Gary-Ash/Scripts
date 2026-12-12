#!/usr/bin/env bash
#*****************************************************************************************
# ocd.sh
#
# Update system software and clean macOS settings
#
# Author   :  Gary Ash <gary.ash@icloud.com>
# Created  :   1-Sep-2026  4:42pm
# Modified :  11-Dec-2026  9:29pm
#
# Copyright © 2026 By Gary Ash All rights reserved.
#*****************************************************************************************

#*****************************************************************************************
# parse the command line for arguments
#*****************************************************************************************
cmd=""
if [[ $# -gt 0 ]]; then
	cmd=$(echo "$1" | tr '[:upper:]' '[:lower:]')

	if [ "$cmd" != "restart" ] && [ "$cmd" != "off" ]; then
		echo "Unknown command option -- $cmd"
		exit 1
	fi
fi
export OCD_OPTION="$cmd"

#*****************************************************************************************
# source in library functions
#*****************************************************************************************
source "/opt/geedbla/lib/shell/lib/get_sudo_password.sh"
source "/opt/geedbla/lib/shell/lib/claude-scrub.sh"

#*****************************************************************************************
# globals
#*****************************************************************************************
export SUDO_PASSWORD
SUDO_SHELL_PID=""
CAFFEINATE=""
SAFARI_PREFS="$HOME/Library/Containers/com.apple.Safari/Data/Library/Preferences/com.apple.Safari"

#*****************************************************************************************
# set a exit trap to make sure the persistent sudo thread is always cleaned up
#*****************************************************************************************
trap finish EXIT

finish() {
	if [[ -n $ZSH_VERSION ]]; then
		setopt local_options no_monitor
	fi

	[[ -n $SUDO_SHELL_PID ]] && kill "$SUDO_SHELL_PID" 2>/dev/null
	[[ -n $CAFFEINATE ]] && kill "$CAFFEINATE" 2>/dev/null
	defaults write "$SAFARI_PREFS" AllowJavaScriptFromAppleEvents -bool false 2>/dev/null
	wait 2>/dev/null
	unset SUDO_SHELL_PID
	unset CAFFEINATE
	unset SUDO_PASSWORD

	if [[ -n $ZSH_VERSION ]]; then
		setopt monitor
	fi
}

#*****************************************************************************************
# keep the Mac awake for the whole run, and log the update commands' output to a file
# outside $TMPDIR, which the cleanup below empties
#*****************************************************************************************
caffeinate -i -s -w $$ &>/dev/null &
CAFFEINATE=$!

error_log="$HOME/Library/Logs/ocd.log"
: >"$error_log"

#*****************************************************************************************
# kill applications
#*****************************************************************************************
killEverything() {
	osascript <<"CLOSE_SCRIPT" &>/dev/null
set backgroundsToKill to ¬
	{	"Safari", ¬
		"Moom", ¬
		"SnippetsLab", ¬
		"Slack", ¬
		"Mona", ¬
		"Pastebot", ¬
		"Alfred 6"}

repeat with appName in backgroundsToKill
	try
		tell application (appName as text) to quit
	end try
end repeat
tell application "System Events"
	try
		set processList to the name of ¬
			every process whose visible is true as string
	on error
		set processList to {}
	end try

	set activeApp to name of first application process whose frontmost is true as string
	repeat with processName in processList
		if processName as string is not equal to activeApp then
			try
				tell application (processName as text) to quit
			end try
		end if
	end repeat
end tell
CLOSE_SCRIPT

	# AirBuddyHelper answers quit with a confirmation dialog, and launchd relaunches it
	# after a signal, so unload its launch agent
	launchctl bootout "gui/$(id -u)/codes.rambo.AirBuddy.AirBuddyHelper" &>/dev/null || true
}

#*****************************************************************************************
# delete all YouTube history through Google My Activity in Safari - Safari's "Allow
# JavaScript from Apple Events" is on only while this runs (finish also turns it off)
#*****************************************************************************************
cleanYouTubeHistory() {
	defaults write "$SAFARI_PREFS" AllowJavaScriptFromAppleEvents -bool true
	osascript <<"YOUTUBE_SCRIPT" &>/dev/null
property historyURL : "https://myactivity.google.com/product/youtube"
property timeoutSeconds : 30

on run
	my ensureSafariRunning()
	tell application "Safari"
		if (count of windows) = 0 then
			make new document with properties {URL:historyURL}
			set historyTab to current tab of front window
		else
			set historyTab to make new tab at end of tabs of front window with properties {URL:historyURL}
			set current tab of front window to historyTab
		end if
	end tell

	try
		my cleanHistory(historyTab)
	on error errMsg number errNum
		my closeTab(historyTab)
		error errMsg number errNum
	end try
	my closeTab(historyTab)
end run

on ensureSafariRunning()
	if application "Safari" is running then return
	tell application "Safari" to launch
	repeat (timeoutSeconds * 2) times
		if application "Safari" is running then return
		delay 0.5
	end repeat
	error "Timed out waiting for Safari to start."
end ensureSafariRunning

on cleanHistory(historyTab)
	my waitFor(historyTab, "String(location.href !== 'about:blank' && document.readyState === 'complete')", "the page to load")
	if my onSignInPage(historyTab) then error "Safari is not signed in to Google."

	my waitForHistoryList(historyTab)
	if my itemCount(historyTab) = 0 then return

	my runJS(historyTab, "document.querySelector('button[jsname=PltDuc]').click()")
	my waitFor(historyTab, "String(!!document.querySelector('li[jsname=KKr5ne]')?.getClientRects().length)", "the Delete all time menu item")
	my runJS(historyTab, "document.querySelector('li[jsname=KKr5ne]').click()")
	my waitFor(historyTab, "String(!!document.querySelector('[jsname=rkUhV] button[jsname=nUV0Pd]')?.getClientRects().length)", "the confirmation dialog")
	my runJS(historyTab, "document.querySelector('[jsname=rkUhV] button[jsname=nUV0Pd]').click()")
	-- reloading while the delete request is in flight could cancel it, so wait for the dialog to go first
	my waitFor(historyTab, "String(!document.querySelector('[jsname=rkUhV] button[jsname=nUV0Pd]')?.getClientRects().length)", "the confirmation dialog to close")
	delay 2

	-- the sentinel disappears only once the reloaded page replaces this one
	my runJS(historyTab, "window.ytCleanerSentinel = true; location.reload()")
	my waitFor(historyTab, "String(!window.ytCleanerSentinel && document.readyState === 'complete')", "the page to reload")
	if my onSignInPage(historyTab) then error "Google asked to verify the account after Delete; history may not be deleted."
	my waitForHistoryList(historyTab)

	set remaining to my itemCount(historyTab)
	if remaining > 0 then error "History still shows " & remaining & " items after Delete."
end cleanHistory

on waitForHistoryList(historyTab)
	my waitFor(historyTab, "String(!!document.querySelector('button[jsname=PltDuc]'))", "the DELETE button")
	-- activity items render after the toolbar
	delay 2
end waitForHistoryList

on onSignInPage(historyTab)
	tell application "Safari" to set pageURL to URL of historyTab
	return pageURL contains "accounts.google.com"
end onSignInPage

on itemCount(historyTab)
	return (my runJS(historyTab, "String(document.querySelectorAll(\"button[aria-label^='Delete activity item']\").length)")) as integer
end itemCount

on waitFor(historyTab, condition, description)
	repeat (timeoutSeconds * 2) times
		if my runJS(historyTab, condition) is "true" then return
		delay 0.5
	end repeat
	error "Timed out waiting for " & description & "."
end waitFor

-- do JavaScript fails or returns missing value while a page is navigating; treat that as "not yet"
on runJS(historyTab, js)
	try
		tell application "Safari" to set jsResult to do JavaScript js in historyTab
		if jsResult is missing value then return ""
		return jsResult as text
	on error
		return ""
	end try
end runJS

on closeTab(historyTab)
	try
		tell application "Safari" to close historyTab
	end try
end closeTab
YOUTUBE_SCRIPT
	defaults write "$SAFARI_PREFS" AllowJavaScriptFromAppleEvents -bool false
}

#-----------------------------------------------------------------------------------------
# SCRIPT MAIN LINE
#-----------------------------------------------------------------------------------------

#*****************************************************************************************
# must run before killEverything quits Safari and safari-cleaner.py trims its cookies
#*****************************************************************************************
cleanYouTubeHistory
killEverything

#*****************************************************************************************
# clear the pasteboard
#*****************************************************************************************
echo -n '' | pbcopy

#*****************************************************************************************
# brew
#*****************************************************************************************
if command -v brew &>/dev/null; then
	brew update &>>"$error_log"
	brew upgrade &>>"$error_log"
	brew upgrade --cask &>>"$error_log"
	brew autoremove &>>"$error_log"
	brew cleanup &>>"$error_log"
	rm -rf "$(brew --cache)" &>/dev/null
fi

#*****************************************************************************************
# Update Github gh extensions
#*****************************************************************************************
if command -v gh &>/dev/null; then
	gh extension upgrade --all &>>"$error_log"
fi

#*********************************************************************************
# ruby update
#*********************************************************************************
if command -v gem &>/dev/null; then
	gem update &>>"$error_log"
	gem cleanup &>>"$error_log"
fi

#*********************************************************************************
# python 3 update
#*********************************************************************************
if command -v pip3 &>/dev/null; then
	python3 -m pip install --upgrade pip &>>"$error_log"
	{ pip3 freeze | cut -d = -f 1 | xargs pip3 install -U; } &>>"$error_log"
	pip3 cache purge &>>"$error_log"
fi

#*****************************************************************************************
# npm update
#*****************************************************************************************
if command -v npm &>/dev/null; then
	npm install -g npm@latest &>>"$error_log"
	npm cache clean --force &>>"$error_log"
fi
#*****************************************************************************************
pkill -f '.*GradleDaemon.*'

qlmanage -r &>/dev/null

find "$HOME" -name "Icon?" -exec chflags hidden {} \; &>/dev/null
#*****************************************************************************************
# clean my git projects and developer areas
#*****************************************************************************************
while IFS= read -r gitDir; do
	[[ -z $gitDir ]] && continue
	cd "$(dirname "$gitDir")" || exit 1
	git gc --aggressive --prune=now &>/dev/null
done < <(find "$HOME/Developer" "$HOME/Documents" -type d -name ".git" 2>/dev/null)

find "$HOME/Developer" -type d -name "*xcuserdatad" ! -name "garyash.xcuserdatad" -exec rm -rf {} \; &>/dev/null
find "$HOME/Documents" -type d -name "*xcuserdatad" ! -name "garyash.xcuserdatad" -exec rm -rf {} \; &>/dev/null
python3 /opt/geedbla/scripts/load-simulator.py &

#*****************************************************************************************
# clean Jekyll website junk
#*****************************************************************************************
find "$HOME/Sites" \( -name "Gemfile.lock" -or -name ".sass-cache" -or -name ".jekyll*" -or -name "_site" -or -name ".jekyll-metadata" \) -exec rm -rfv {} \; &>/dev/null
find "$HOME/Developer" \( -name "Gemfile.lock" -or -name ".sass-cache" -or -name ".jekyll*" -or -name "_site" -or -name ".jekyll-metadata" \) -exec rm -rfv {} \; &>/dev/null

find "$HOME/Library/Application Support/AddressBook" -name "*.abbu.tbz" -delete &>/dev/null
find "/Users/Shared/CleanMyMac_5/" -depth 1 ! -name ".licence" -exec rm -rfv {} \; &>/dev/null

#*****************************************************************************************
# clean and reset Safari
#*****************************************************************************************
python3 /opt/geedbla/scripts/safari-cleaner.py &>/dev/null

#*****************************************************************************************
# setup the sudo until the script is done
#*****************************************************************************************
SUDO_PASSWORD="$(get_sudo_password)"
echo "$SUDO_PASSWORD" | sudo --validate --stdin &>/dev/null
while true; do
	sudo --non-interactive -E true
	sleep 20
done &

export SUDO_SHELL_PID=$!

#*****************************************************************************************
# make sure Applications folder permission and ownership is correct
#*****************************************************************************************
sudo chown -R garyash:admin /opt/geedbla/* &>/dev/null
sudo chown -R root:admin /Applications/* &>/dev/null
sudo chmod -R 775 /Applications/* &>/dev/null

sudo /System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -r -domain local -domain system -domain user &>/dev/null

#*****************************************************************************************
# empty trash
#*****************************************************************************************
sudo rm -rf ~/.Trash /Volumes/*/.Trashes &>/dev/null
rm -rf "$HOME/Library/Mobile Documents/com~apple~CloudDocs/.Trash"

#*****************************************************************************************
# sweep .DS_Store files - they record folder contents and window state
#*****************************************************************************************
find "$HOME" -type f -name ".DS_Store" -delete &>/dev/null
sudo find /Applications -type f -name ".DS_Store" -delete &>/dev/null

#*****************************************************************************************
# AI Cleanup (Claude)
#*****************************************************************************************
if jq "$(claude_scrub_filter)" "$HOME/.claude.json" >"$HOME/.claude.json1"; then
	mv -f "$HOME/.claude.json1" "$HOME/.claude.json"
else
	rm -f "$HOME/.claude.json1"
fi
rm -f ~/.claude.json.backup.*

#*****************************************************************************************
# clean up Time Machine local backups and turn it back on
#*****************************************************************************************
if tmutil status | grep -q "Running = 1"; then
	sudo tmutil stopbackup
fi
sudo tmutil thinlocalsnapshots / 100000000000 4 &>/dev/null
#*****************************************************************************************
# Clean Messages
#*****************************************************************************************
DB="$HOME/Library/Messages/chat.db"

# Quit Messages
osascript -e 'tell application "Messages" to quit' 2>/dev/null
sleep 2

# Save triggers, drop them, delete data, restore triggers
sqlite3 "$DB" <<'SQL'
-- Save all trigger definitions
.mode list
.output /tmp/messages_triggers.sql
SELECT sql || ';' FROM sqlite_master WHERE type='trigger' AND sql IS NOT NULL;
.output stdout

-- Drop all triggers
DROP TRIGGER IF EXISTS update_message_date_after_update_on_message;
DROP TRIGGER IF EXISTS add_to_sync_deleted_messages;
DROP TRIGGER IF EXISTS before_deleting_chat_delete_chat_background_trigger;
DROP TRIGGER IF EXISTS after_delete_on_chat_message_join;
DROP TRIGGER IF EXISTS add_to_deleted_messages;
DROP TRIGGER IF EXISTS after_delete_on_chat_handle_join;
DROP TRIGGER IF EXISTS after_insert_on_message_attachment_join;
DROP TRIGGER IF EXISTS after_delete_on_message;
DROP TRIGGER IF EXISTS delete_associated_messages_after_delete_on_message;
DROP TRIGGER IF EXISTS verify_chat_update;
DROP TRIGGER IF EXISTS after_insert_on_chat_message_join;
DROP TRIGGER IF EXISTS add_to_sync_deleted_attachments;
DROP TRIGGER IF EXISTS after_delete_on_message_plugin;
DROP TRIGGER IF EXISTS before_delete_on_attachment;
DROP TRIGGER IF EXISTS after_delete_on_message_attachment_join;
DROP TRIGGER IF EXISTS after_delete_on_attachment;
DROP TRIGGER IF EXISTS after_delete_on_chat;
DROP TRIGGER IF EXISTS update_last_failed_message_date;
DROP TRIGGER IF EXISTS after_delete_on_chat_recoverable_message_join;
DROP TRIGGER IF EXISTS verify_chat_insert;
DROP TRIGGER IF EXISTS chat_service_on_insert_chat_message_join;
DROP TRIGGER IF EXISTS before_delete_chat_update_sync_chat_deletes;
DROP TRIGGER IF EXISTS message_index_state_propagation;
DROP TRIGGER IF EXISTS message_index_state_clear;
DROP TRIGGER IF EXISTS index_metrics_delete_propagation;
DROP TRIGGER IF EXISTS index_metrics_update_propagation;
DROP TRIGGER IF EXISTS index_metrics_insert_propagation;

-- Clear all data
DELETE FROM message_attachment_join;
DELETE FROM chat_message_join;
DELETE FROM chat_handle_join;
DELETE FROM chat_recoverable_message_join;
DELETE FROM deleted_messages;
DELETE FROM recoverable_message_part;
DELETE FROM sync_deleted_messages;
DELETE FROM sync_deleted_chats;
DELETE FROM sync_deleted_attachments;
DELETE FROM unsynced_removed_recoverable_messages;
DELETE FROM message;
DELETE FROM attachment;
DELETE FROM chat;
DELETE FROM handle;

VACUUM;
SQL

# Restore triggers
sqlite3 "$DB" </tmp/messages_triggers.sql 2>/dev/null
rm -f /tmp/messages_triggers.sql

#*****************************************************************************************
# reset the Mail, Notes, Safari, Calendar and Reminders windows to their defaults - killEverything quit them
#*****************************************************************************************
for domain in com.apple.mail com.apple.Notes com.apple.Safari com.apple.iCal com.apple.reminders; do
	defaults export "$domain" - 2>/dev/null | python3 -c '
import plistlib, re, sys
for key in plistlib.loads(sys.stdin.buffer.read()):
    if re.match(r"NSWindow Frame |NSSplitView Subview Frames |NSToolbar Configuration |NSOutlineView Items |DefaultWindowState$|ColumnConfiguration$", key):
        print(key)
' | while IFS= read -r key; do
		defaults delete "$domain" "$key" 2>/dev/null
	done
	rm -rf "$HOME/Library/Containers/$domain/Data/Library/Saved Application State/"*
done

# the Siri AI agent (com.apple.campo) hosts the Apps.app panel; once moved it reopens at the
# saved spot instead of centered, and launchd relaunches the agent after the kill
defaults delete com.apple.campo userHasMovedWindow 2>/dev/null
defaults delete com.apple.campo lastWindowPosition 2>/dev/null
killall "Siri AI" 2>/dev/null

#*****************************************************************************************
# reset the emoji & symbols picker - Messages (quit above) and the picker must be stopped
# before the deletes, because either one writes its in-memory recents back when it exits
#*****************************************************************************************
killall CharacterPalette EmojiFunctionRowIM 2>/dev/null
# the XPC file-service helper ignores SIGTERM
killall -KILL com.apple.CharacterPicker.FileService 2>/dev/null

defaults delete com.apple.EmojiPreferences 2>/dev/null
defaults delete com.apple.CharacterPicker 2>/dev/null
# StickerKit shares the recents list across apps; the picker reseeds from Messages' copy
defaults delete com.apple.MobileSMS com.apple.StickerKit.DataSourceState.UnifiedRecentImageGlyphDataSource 2>/dev/null
rm -f "$HOME/Library/Containers/com.apple.CharacterPaletteIM/Data/Library/Preferences/com.apple.CharacterPaletteIM.plist"
rm -f "$HOME/Library/Containers/com.apple.CharacterPaletteIM/Data/Library/Preferences/com.apple.EmojiCache.plist"

# cfprefsd caches prefs in memory and would write the old values back
killall -u "$USER" cfprefsd 2>/dev/null

#*****************************************************************************************
# strip junk keys, recent-file lists, and caches from app preferences and folders
#*****************************************************************************************
sudo -E /usr/bin/python3 - "${CLAUDE_JUNK_PATHS[@]}" <<'PYTHON_CLEANUP' &>/dev/null
# *****************************************************************************************
# libraries used
# *****************************************************************************************
import datetime
import glob
import json
import os
import plistlib
import re
import shutil
import subprocess
import sys

# *****************************************************************************************
# globals
# *****************************************************************************************
HOME = os.environ["HOME"]

PLIST_KEYS_TO_DELETE = (
    "ChatAPIIdentifier",
    "ChatGPTModel",
    "ClaudeModel",
    "NSWindow Frame ChatGPTKeyEntryPanel",
    "ListSignupEmailAddress",
    "ListSignupUserName",
    "NewBookmarksLocationUUID",
    "RecentSearchStrings",
    "FXRecentFolders",
    "GoToField",
    "RecentApplications",
    "RecentDocuments",
    "RecentServers",
    "Hosts",
    "ExpandedURLs",
    "last_textureFileName",
    "FXLastSearchScope",
    "NSNavPanel",
    "NSNavRecentPlaces",
    "NSNavLastRootDirectory",
    "NSNavLastCurrentDirectory",
    "LRUDocumentPaths",
    "TSAOpenedTemplates.Pages",
    "SelectedURLs",
    "findHistory",
    "replaceHistory",
    "MGRecentURLPropertyLists",
    "OakFindPanelOptions",
    "Folder Search Options",
    "recentFileList",
    "RecentDirectories",
    "NSRecentXCProjectDocuments",
    "last_dataFileName",
    "lastSpritesFolder",
    "main.lastFileName",
    "defaults.settingsAbsPath",
    "DefaultCheckOutDirectory",
    "RecentWorkingCopies",
    "kProjectBasePath",
    "LastOpenedScene",
    "ABBookWindowController-MainBookWindow-personListController",
    "IDEFileTemplateChooserAssistantSelectedTemplateCategory",
    "IDEFileTemplateChooserAssistantSelectedTemplateName",
    "IDERecentEditorDocuments",
    "XCOpenWorkspaceDocuments",
    "IDETemplateCompletionDefaultPath",
    "IDETemplateOptions",
    "IDEDefaultPrimaryEditorFrameSizeForPaths",
    "IDEDocViewerLastViewedURLKey",
    "IDESourceControlRecentsFavoritesRepositoriesUserDefaultsKey",
    "Xcode3ProjectTemplateChooserAssistantSelectedTemplateCategory",
    "Xcode3ProjectTemplateChooserAssistantSelectedTemplateName",
    "Xcode3TargetTemplateChooserAssistantSelectedTemplateCategory",
    "Xcode3TargetTemplateChooserAssistantSelectedTemplateName",
    "Xcode3ProjectTemplateChooserAssistantSelectedTemplateSection",
    "last_name",
    "findRecentPlaces",
    "RecentWebSearches",
    "recentSearches",
    "Xcode3TargetTemplateChooserAssistantSelectedTemplateName_macOS",
    "Xcode3TargetTemplateChooserAssistantSelectedTemplateName_iOS",
    "Xcode3TargetTemplateChooserAssistantSelectedTemplateName_tvOS",
    "SGTRecentFileSearches",
    "IDEDistributionPlanSelection",
    "IDEFileTemplateChooserAssistantSelectedTemplateSection",
    "Xcode3ProjectTemplateChooserAssistantSelectedTemplateName_tvOS",
    "IDEFileTemplateChooserAssistantSelectedTemplateName_tvOS",
    "Xcode3ProjectTemplateChooserAssistantSelectedTemplateName_iOS",
    "Xcode3ProjectTemplateChooserAssistantSelectedTemplateName_Multiplatform",
    "Xcode3ProjectTemplateChooserAssistantSelectedTemplateName_macOS",
    "Xcode3TargetTemplateChooserAssistantSelectedTemplateName_Multiplatform",
    "Xcode3TargetTemplateChooserAssistantSelectedTemplateSection",
    "DVTTextCompletionRecentCompletions",
    "GoToFieldHistory",
    "HistoryColors",
    "recentSearchHints",
    "SHKRecentServices",
    "FavoriteColors",
    "LastSetWindowSizeForDocument",
    "recentCatalogPaths",
    "IDELastBreakpointActionClassName",
    "RecentFindStrings",
    "IDEFileTemplateChooserAssistantSelectedTemplateName_iOS",
    "RecentReplaceStrings",
    "IDESwiftMigrationAssistantReviewFilesSelectedChoice",
    "IDERunActionSelectedTab",
    "DVTIgnoredDevices",
    "IBGlobalLastEditorDocumentClassName",
    "IBDocumentOutlineViewMode",
    "IDELibrary.lastSelectedLibraryExtensionIDByEditorID",
    "IBGlobalLastEditorTargetRuntime",
    "CurrentAlertPreferencesSelection",
    "DVTRecentCustomColors",
    "IDEProvisioningTeamManagerLastSelectedTeamID",
    "BKRecentsLastCleared",
    "BKPreviouslyOpenedBookIDs",
    "RecentMoveAndCopyDestinations",
    "DownloadsFolderListViewSettingsVersion",
    "recent_viewed",
    "RecentsArrangeGroupViewBy",
    "IDEAppChooserRecentApplications-My Mac",
    "RecentRegions",
    "IDEFileTemplateChooserAssistantSelectedTemplateName_macOS",
    "lastSource",
    "lastReplacement",
    "lastRegex",
    "TSARecentOpenedDocumentTimestamps",
    "TSAOpenedTemplates.Numbers",
    "FindDialog_SearchReplaceHistory",
    "ApplicationSleepState",
    "ApplicationAutoSaveState",
    "CurrentWorkspaceDocumentName",
    "FindDialog_SelectedSourceNodes",
    "NSOSPLastRootDirectory",
    "RecentItemsData",
    "PropertyWindowsToReopen",
    "LastPersistenceCleanupDateKey",
    "XCCArchiveReminderPromptDate",
    "OpenDocuments",
    "IDEAppStatisticsXcodeVersionMetricsHistoryStorage",
    "IDE_CA_Daily_LastReport",
    "IDE_CA_Daily_UptimeHours",
    "IDE_CA_Daily_SessionCount",
    "PreferencesSnapshotDate",
    "LastOpenByNameString",
    "IDEChatUserSelectedDefaultChatModelDefinitionIdentifier",
    "IDEAnalyticsMetricsNotifications.AnalyticsMetricsNotificationsController.lastRefreshAttemptDate",
    "SULastCheckedDate",
    "LastLaunchOSVersion",
    "savedLastOpen",
    "IDELastViewedSettingsPane",
    "LastTerminalStartTime",
    "IDEMostRecentPostFLEDate",
    "RecentTemplates",
)

# *****************************************************************************************
# each entry is a glob pattern and a keep_root flag - a true flag empties the directory
# but leaves the directory itself in place
# *****************************************************************************************
ITEMS_TO_DELETE = (
    (
        f"{HOME}/Library/Containers/com.apple.corerecents.recentsd/Data/Library/Recents",
        0,
    ),
    (
        f"{HOME}/Library/Application Support/com.apple.sharedfilelist/com.apple.LSSharedFileList.ApplicationRecentDocuments",
        0,
    ),
    (
        f"{HOME}/Library/Application Support/com.apple.sharedfilelist/com.apple.LSSharedFileList.RecentDocuments.sfl3",
        0,
    ),
    (
        f"{HOME}/Library/Application Support/com.apple.sharedfilelist/com.apple.LSSharedFileList.ProjectsItems.sfl3",
        0,
    ),
    (
        f"{HOME}/Library/Application Support/com.apple.sharedfilelist/com.apple.LSSharedFileList.RecentApplications.sfl3",
        0,
    ),
    (
        f"{HOME}/Library/Application Support/com.apple.sharedfilelist/com.apple.LSSharedFileList.RecentServers.sfl3",
        0,
    ),
    (
        f"{HOME}/Library/Application Support/com.apple.sharedfilelist/com.apple.LSSharedFileList.RecentHosts.sfl3",
        0,
    ),
    (f"{HOME}/Library/Preferences/com.googlecode.iterm2.private.plist", 0),
    (f"{HOME}/Library/Preferences/com.apple.dock.extra.plist", 0),
    (f"{HOME}/Library/Preferences/us.zoom.ZoomClips.plist", 0),
    (f"{HOME}/Library/Preferences/org.sparkle-project.Sparkle.Autoupdate.plist", 0),
    (f"{HOME}/.proxyman-data", 0),
    (f"{HOME}/.hawtjni", 0),
    (f"{HOME}/.npm", 0),
    (f"{HOME}/.konan", 0),
    (f"{HOME}/.ssh/known_hosts.old", 0),
    (f"{HOME}/.cocoapods", 0),
    (f"{HOME}/.swiftpm", 0),
    (f"{HOME}/.fastlane", 0),
    (f"{HOME}/.subversion", 0),
    (f"{HOME}/.node_modules", 0),
    (f"{HOME}/.android/", 0),
    (f"{HOME}/.cache/", 0),
    (f"{HOME}/.ruff_cache", 0),
    (f"{HOME}/.bash_history", 0),
    (f"{HOME}/.python_history", 0),
    (f"{HOME}/.zcompcache", 0),
    (f"{HOME}/.zsh_history", 0),
    (f"{HOME}/.bundle", 0),
    (f"{HOME}/.gem", 0),
    (f"{HOME}/Library/Caches/Yarn", 0),
    (f"{HOME}/.oracle_jre_usage", 0),
    (f"{HOME}/.bash_sessions", 0),
    (f"{HOME}/.gradle", 0),
    (f"{HOME}/.recently-used", 0),
    (f"{HOME}/.cmake", 0),
    (f"{HOME}/.solargraph", 0),
    (f"{HOME}/.TemporaryItems", 0),
    (f"{HOME}/.thumbnails", 0),
    (f"{HOME}/.config/zsh/.zsh_sessions", 0),
    (f"{HOME}/.config/zsh/histfile", 1),
    (f"{HOME}/.config/zsh/.zsh_history", 1),
    (f"{HOME}/.config/zsh/zcompdump-*", 1),
    (f"{HOME}/triald-*.ips", 1),
    (f"{HOME}/.config/configstore", 0),
    (f"{HOME}/Pictures/Pixelmator Pro Sidecar Files/", 0),
    (f"{HOME}/Library/Application Support/BBEdit/Workspaces", 0),
    (f"{HOME}/Library/Logs/Xcode/Coding Assistant", 0),
    (
        f"{HOME}/Library/Containers/com.barebones.bbedit/Data/Library/BBEdit/Rescued Documents",
        1,
    ),
    (
        f"{HOME}/Library/Containers/com.barebones.bbedit/Data/Library/BBEdit/Auto-Save Recovery",
        0,
    ),
    (f"{HOME}/Library/Containers/com.barebones.bbedit/Data/Sleep State.appstate", 0),
    (f"{HOME}/Library/Autosave Information", 0),
    (f"{HOME}/Library/Caches/org.carthage.CarthageKit", 0),
    (f"{HOME}/Library/Saved Application State", 0),
    (f"{HOME}/Library/Application Support/Steam", 0),
    (f"{HOME}/Library/Application Support/iLifeMediaBrowser", 0),
    (f"{HOME}/Library/Application Support/CrashReporter", 1),
    (f"{HOME}/Library/Application Support/CallHistoryDB", 0),
    (f"{HOME}/Library/Application Support/CallHistoryTransactions", 0),
    (f"{HOME}/Library/Application Support/dmd", 0),
    (f"{HOME}/Library/Application Support/iMovie", 0),
    (f"{HOME}/Library/Application Support/Translation", 0),
    (f"{HOME}/Library/Developer/CoreSimulator/Caches", 0),
    (f"{HOME}/Library/Developer/Xcode/UserData/IDEEditorInteractivityHistory", 0),
    (f"{HOME}/Library/Developer/Xcode/DocumentationCache", 0),
    (f"{HOME}/Library/Developer/Xcode/.derived-data-log*", 0),
    (f"{HOME}/Library/Developer/Xcode/DocumentationIndex", 0),
    (f"{HOME}/Library/Developer/Xcode/Products", 0),
    (f"{HOME}/Library/Caches/Homebrew", 0),
    (f"{HOME}/Library/Cookies/Hocom.kapeli.dashdoc.binarycookies", 0),
    (f"{HOME}/Library/Cookies/org.m0k.transmission.binarycookies", 0),
    (f"{HOME}/Library/Caches/com.apple.dt.Xcode", 0),
    (f"{HOME}/Pictures/iSkysoft VideoConverterUltimate", 0),
    (f"{HOME}/Movies/iSkysoft VideoConverterUltimate", 0),
    (f"{HOME}/Library/Preferences/com.apple.LaunchServices", 0),
    (f"{HOME}/Library/Preferences/UITextInputContextIdentifiers.plist", 0),
    (f"{HOME}/Library/Preferences/com.apple.EmojiCache.plist", 1),
    (f"{HOME}/Library/Preferences/com.apple.EmojiPreferences.plist", 1),
    (f"{HOME}/Movies/Motion Templates.localized", 0),
    (f"{HOME}/Movies/Untitled.fcpbundle", 0),
    (f"{HOME}/Movies/iMovie Library.imovielibrary", 0),
    (f"{HOME}/Movies/iMovie Theater.theater", 0),
    (f"{HOME}/Music/Audio Music Apps", 0),
    (f"{HOME}/Library/Application Support/kotlin", 0),
    (f"{HOME}/Library/Application Support/Mozilla", 0),
    (f"{HOME}/Library/Application Support/JetBrains", 0),
    (f"{HOME}/Library/Application Support/Battle.net", 0),
    (f"{HOME}/Library/org.swift.swiftpm", 0),
    (f"{HOME}/Music/Logic", 0),
    (f"{HOME}/Library/Cookies/com.apple.Safari.SearchHelper.binarycookies", 0),
    (f"{HOME}/Library/Application Support/iPhone Simulator", 0),
    (f"{HOME}/Library/Messages/Archive", 0),
    (f"{HOME}/Library/Messages/Attachments", 0),
    (f"{HOME}/Library/Metadata/com.apple.IntelligentSuggestions", 1),
    (f"{HOME}/Library/Application Support/Xcode", 1),
    (f"{HOME}/Library/Developer/Xcode/Archives", 0),
    (f"{HOME}/Library/Developer/Xcode/snapshots", 0),
    (f"{HOME}/Library/Developer/Xcode/CodingAssistant/ClaudeAgentConfig", 1),
    (f"{HOME}/Library/Developer/Xcode/UserData/*.xcuserstate", 1),
    (f"{HOME}/Library/Developer/Xcode/UserData/CodingAssistant", 1),
    (f"{HOME}/Library/Application Support/Alfred/Caches", 1),
    (f"{HOME}/Library/Application Support/Alfred/Workflow Data", 1),
    (
        f"{HOME}/Library/Application Support/Sublime Merge/Local/Backup Session.sublime_session",
        0,
    ),
    (f"{HOME}/Library/Application Support/Sublime Merge/Log", 0),
    (f"{HOME}/Library/Application Support/Sublime Merge/Cache", 1),
    (f"{HOME}/Library/Application Support/Sublime Text/Backup", 0),
    (f"{HOME}/Library/Application Support/Sublime Text/Cache", 1),
    (f"{HOME}/Library/Application Support/Sublime Text/Index", 1),
    (f"{HOME}/Library/Application Support/Sublime Text/Log", 0),
    (f"{HOME}/Library/Application Support/Sublime Text/Trash", 0),
    (
        f"{HOME}/Library/Application Support/Sublime Text/Local/Backup Auto Save Session.sublime_session",
        0,
    ),
    (
        f"{HOME}/Library/Application Support/Sublime Text/Local/Backup Session.sublime_session",
        0,
    ),
    (
        f"{HOME}/Library/Application Support/Sublime Text/Packages/User/Package Control.cache",
        1,
    ),
    (f"{HOME}/Library/Application Support/Sublime Text (Safe Mode)", 0),
    (f"{HOME}/Library/Caches/com.apple.Safari/Webpage Previews", 1),
    (f"{HOME}/Library/Caches/com.apple.Safari/Cache.*", 1),
    (f"{HOME}/Library/Caches/com.apple.Safari/fsCachedData", 1),
    (f"{HOME}/Library/Caches/com.apple.Safari/WebKitCache", 1),
    (f"{HOME}/Library/Safari/Configurations.plist.signed", 1),
    (f"{HOME}/Library/Caches/com.apple.Safari/Cache.db", 1),
    (f"{HOME}/Library/Safari/CloudBookmarksMigrationCoordinator", 0),
    (f"{HOME}/Library/Safari/Cloud*", 1),
    (f"{HOME}/Library/Safari/LastSession.plist", 1),
    (f"{HOME}/Library/Safari/TopSites.plist", 1),
    (f"{HOME}/Library/Safari/Downloads.plist", 1),
    (f"{HOME}/Library/Safari/WebFeedSources.plist", 1),
    (f"{HOME}/Library/Safari/SearchDescriptions.plist", 1),
    (f"{HOME}/Library/Safari/RecentlyClosedTabs.plist", 1),
    (f"{HOME}/Library/Preferences/test_network.plist", 1),
    (f"{HOME}/Library/Preferences/com.apple.sharekit.recents.plist", 1),
    (f"{HOME}/Library/Preferences/com.trolltech.plist", 1),
    (f"{HOME}/Library/Preferences/com.qtproject.plist", 1),
    (f"{HOME}/Library/Application Support/Dash/Temp", 1),
    (f"{HOME}/Library/Developer/Xcode/UserData/IB Support", 0),
    (
        f"{HOME}/Library/Containers/com.koolesache.ColorSnapper2/Data/Library/Caches/com.koolesache.ColorSnapper2",
        0,
    ),
    (f"{HOME}/Library/Colors/NSColorPanelSwatches.plist", 1),
    (f"{HOME}/Library/Preferences/embeddedBinaryValidationUtility.plist", 1),
    (f"{HOME}/Library/Application Support/Microsoft Edge/Default/Sessions", 0),
    (f"{HOME}/Library/Application Support/Microsoft Edge/Default/*History*", 0),
    (f"{HOME}/Library/Application Support/Microsoft Edge/Default/Local Storage", 0),
    (f"{HOME}/Library/Application Support/Microsoft Edge/Default/Top Sites", 0),
    (f"{HOME}/Library/Application Support/Microsoft Edge/Default/Top Sites-journal", 0),
    (f"{HOME}/Library/Preferences/diagnostics_agent.plist", 0),
    (f"{HOME}/Library/Preferences/sharedfilelistd.plist", 0),
    (f"{HOME}/Library/Application Support/Google/Chrome/Profile 1/History", 0),
    (f"{HOME}/Library/Application Support/Google/Chrome/Profile 1/History-journal", 0),
    (f"{HOME}/Library/Application Support/Google/Chrome/Profile 1/Top Sites", 0),
    (
        f"{HOME}/Library/Application Support/Google/Chrome/Profile 1/Top Sites-journal",
        0,
    ),
    (f"{HOME}/Library/Application Support/Google/Chrome/Profile 1/Visited Links", 0),
    (
        f"{HOME}/Library/Containers/com.apple.iBooksX/Data/Documents/BCRecentlyOpenedBooksDB",
        0,
    ),
    (
        f"{HOME}/Library/Containers/com.runisoft.Video-Joiner-and-Merger/Data/Library/Preferences/com.runisoft.Video-Joiner-and-Merger.plist",
        0,
    ),
    (
        f"{HOME}/Library/Containers/com.bridgetech.asset-catalog/Data/Library/Application Support/saved_asset_catalog_creator",
        0,
    ),
    (f"{HOME}/Library/Caches/com.apple.Music/SubscriptionPlayCache/", 0),
    (f"{HOME}/Library/Application Support/iTerm2/SavedState/lock", 0),
    ("/Library/Logs", 1),
    ("/opt/geedbla/.mypy_cache", 0),
    ("/opt/geedbla/.pytest_cache", 0),
    ("/opt/geedbla/.ruff_cache", 0),
    ("/opt/geedbla/*/__pycache__", 0),
    ("/opt/geedbla/*/*/__pycache__", 0),
    (
        "/private/var/folders/sf/_p_7qs4n7gg_r4yrrrvmphd00000gn/C/us.zoom.ZoomAutoUpdater",
        0,
    ),
    (
        "/private/var/folders/3j/tgfs5z8x2wg2krlgnzj4jzc00000gn/C/com.koolesache.ColorSnapper2",
        0,
    ),
    (
        "/private/var/folders/3j/tgfs5z8x2wg2krlgnzj4jzc00000gn/T/com.koolesache.ColorSnapper2",
        0,
    ),
    (
        "/private/var/folders/3j/tgfs5z8x2wg2krlgnzj4jzc00000gn/C/com.koolesache.ColorSnapper2Helper",
        0,
    ),
    (
        "/private/var/folders/3j/tgfs5z8x2wg2krlgnzj4jzc00000gn/T/com.koolesache.ColorSnapper2Helper",
        0,
    ),
) + tuple((f"{HOME}/{path}", 0) for path in sys.argv[1:])


# *****************************************************************************************
# read a property list, remembering whether it was stored as XML or binary
# *****************************************************************************************
def readPlist(plistFile):
    try:
        with open(plistFile, "rb") as handle:
            data = handle.read()
        plist = plistlib.loads(data)
    except Exception:
        # this walks every plist on the machine - a malformed one must not stop the run
        return None, None

    if not isinstance(plist, dict):
        return None, None

    fmt = plistlib.FMT_BINARY if data[:8] == b"bplist00" else plistlib.FMT_XML
    return plist, fmt


# *****************************************************************************************
# rewrite a property list in place so the file keeps its owner, group and permissions
# *****************************************************************************************
def writePlist(plistFile, plist, fmt):
    try:
        data = plistlib.dumps(plist, fmt=fmt)
    except Exception:
        return

    try:
        with open(plistFile, "wb") as handle:
            handle.write(data)
    except OSError:
        pass


# *****************************************************************************************
# run the defaults command, as the sudo user when running as root
# *****************************************************************************************
def runDefaults(*arguments):
    sudoUser = os.environ.get("SUDO_USER")
    asUser = ["sudo", "-u", sudoUser] if os.geteuid() == 0 and sudoUser else []
    subprocess.run(
        [*asUser, "defaults", *arguments],
        check=False,
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
    )


# *****************************************************************************************
# remove every top-level key the predicate picks out of a property list with defaults
# *****************************************************************************************
def deleteKeysWithDefaults(plistFile, shouldDelete):
    plist, _ = readPlist(plistFile)
    if plist is None:
        return

    domain = plistFile.removesuffix(".plist")
    for key in list(plist):
        if shouldDelete(key):
            runDefaults("delete", domain, key)


# *****************************************************************************************
# set a value with defaults, only when the property list already exists so none is created
# *****************************************************************************************
def writeDefaults(plistFile, *arguments):
    plist, _ = readPlist(plistFile)
    if plist is None:
        return

    runDefaults("write", plistFile.removesuffix(".plist"), *arguments)


# *****************************************************************************************
# remove a file, a symlink or the contents of a directory tree
# *****************************************************************************************
def removeTree(path, keepRoot):
    if os.path.islink(path) or not os.path.isdir(path):
        try:
            os.unlink(path)
        except OSError:
            pass
        return

    try:
        entries = os.listdir(path)
    except OSError:
        return

    for entry in entries:
        child = os.path.join(path, entry)
        if os.path.islink(child) or not os.path.isdir(child):
            try:
                os.unlink(child)
            except OSError:
                pass
        else:
            shutil.rmtree(child, ignore_errors=True)

    if not keepRoot:
        try:
            os.rmdir(path)
        except OSError:
            pass


# *****************************************************************************************
# Books
# *****************************************************************************************
def books():
    datestring = datetime.datetime.now(datetime.timezone.utc).strftime(
        "%Y-%m-%dT%H:%M:%SZ"
    )

    writeDefaults(
        f"{HOME}/Library/Containers/com.apple.iBooksX/Data/Library/Preferences/com.apple.iBooksX.plist",
        "BKRecentsLastCleared",
        "-string",
        datestring,
    )


# *****************************************************************************************
# Sublime Text
# *****************************************************************************************
def sublimeText():
    filename = (
        f"{HOME}/Library/Application Support/Sublime Text/Local/Session.sublime_session"
    )
    keysToDelete = (
        "auto_complete",
        "file_history",
        "replace",
        "find_state",
        "find_in_files",
        "project",
        "buffers",
        "command_palette",
        "expanded_folders",
        "workspace_name",
        "folders",
        "console",
        "groups",
    )

    if not os.path.exists(filename):
        return

    with open(filename, "rb") as configFile:
        config = json.loads(configFile.read())

    config.pop("workspaces", None)
    config.pop("folder_history", None)
    for key in keysToDelete:
        config.pop(key, None)

    settings = config.get("settings")
    if isinstance(settings, dict):
        newWindowSettings = settings.get("new_window_settings")
        for key in keysToDelete:
            if isinstance(newWindowSettings, dict):
                newWindowSettings.pop(key, None)
            settings.pop(key, None)

    windows = config.get("windows") or []
    if windows:
        window = windows[0]
        for key in keysToDelete:
            window.pop(key, None)
        window["console"] = {"height": 220.0}
        config["windows"] = [window]

    with open(filename, "w", encoding="UTF-8") as configFile:
        configFile.write(json.dumps(config))

    writeDefaults(
        f"{HOME}/Library/Preferences/com.sublimetext.4.plist",
        "NSNavLastRootDirectory",
        "-string",
        f"{HOME}/Developer/",
    )


# *****************************************************************************************
# Sublime Merge
# *****************************************************************************************
def sublimeMerge():
    filename = f"{HOME}/Library/Application Support/Sublime Merge/Local/Session.sublime_session"
    keysToDelete = ("recent", "select_repository", "windows", "window_positions")

    if not os.path.exists(filename):
        return

    with open(filename, "rb") as configFile:
        config = json.loads(configFile.read())

    for key in keysToDelete:
        config.pop(key, None)
    config["project_dir"] = f"{HOME}/Developer"

    with open(filename, "w", encoding="UTF-8") as configFile:
        configFile.write(json.dumps(config))

    writeDefaults(
        f"{HOME}/Library/Preferences/com.sublimemerge.plist",
        "NSNavLastRootDirectory",
        "-string",
        f"{HOME}/Developer/",
    )


# *****************************************************************************************
# BBEdit
# *****************************************************************************************
def BBEdit():
    files = (
        f"{HOME}/Library/Containers/com.barebones.bbedit/Data/Library/Preferences/com.barebones.bbedit.plist",
        f"{HOME}/Library/Application Support/BBEdit/Setup/BBEdit Preferences Backup.plist",
    )
    checksum = re.compile(r"~[0-9A-Fa-f]{40}$")

    def isWindowStateOrChecksum(key):
        return (
            key.startswith("InstaprojectWindowSavedBounds")
            or key.startswith("ImageDisplayGrayLevel_")
            or key.startswith("ApplyTextTransformPanelSaved")
            or checksum.match(key)
        )

    for plistFile in files:
        deleteKeysWithDefaults(plistFile, isWindowStateOrChecksum)


# *****************************************************************************************
# Texture Packer
# *****************************************************************************************
def texturePacker():
    deleteKeysWithDefaults(
        f"{HOME}/Library/Preferences/de.code-and-web.TexturePacker.plist",
        lambda key: "Users" in key,
    )


# *****************************************************************************************
# Podcast
# *****************************************************************************************
def podcastapp():
    deleteKeysWithDefaults(
        f"{HOME}/Library/Containers/com.apple.podcasts/Data/Library/Preferences/com.apple.podcasts.plist",
        lambda key: "playState:" in key,
    )


# *****************************************************************************************
# Pixelmator Pro
# *****************************************************************************************
def pixelmatorPro():
    deleteKeysWithDefaults(
        f"{HOME}/Library/Containers/com.pixelmatorteam.pixelmator.x/Data/Library/Preferences/com.pixelmatorteam.pixelmator.x.plist",
        lambda key: key
        in (
            "lastUsedColorDepthType",
            "lastUsedImageDPI",
            "lastUsedImageSize",
            "lastUsedUnitType",
        ),
    )

    library = f"{HOME}/Library/Group Containers/4R6749AYRE.com.pixelmator/Library/Application Support/com.pixelmatorteam.pixelmator.x/Presets/Documents.library"
    for collectionFile in glob.glob(f"{library}/collections/*.plist"):
        collection, fmt = readPlist(collectionFile)
        if collection is None or collection.get("name") != "Recents":
            continue

        for presetId in collection.get("presets-list", []):
            removeTree(f"{library}/presets/{presetId}.plist", 0)

        collection["presets-list"] = []
        writePlist(collectionFile, collection, fmt)


# *****************************************************************************************
# strip the junk keys out of a single property list
# *****************************************************************************************
def processFile(plistFile):
    plist, fmt = readPlist(plistFile)
    if plist is None:
        return

    domain = plistFile.removesuffix(".plist")
    deletedWithDefaults = False
    for key in PLIST_KEYS_TO_DELETE:
        if key in plist:
            runDefaults("delete", domain, key)
            deletedWithDefaults = True

    # defaults rewrote the file, so reload it before touching the nested values
    if deletedWithDefaults:
        plist, fmt = readPlist(plistFile)
        if plist is None:
            return

    dirty = False
    values = plist.get("values")
    if isinstance(values, dict):
        for key in PLIST_KEYS_TO_DELETE:
            if key in values:
                del values[key]
                dirty = True

    if dirty:
        writePlist(plistFile, plist, fmt)


# *****************************************************************************************
# process the plists in the Preferences and Containers folders
# *****************************************************************************************
def plists():
    subprocess.run(
        ["killall", "Dock", "Finder", "recentsd"],
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
    )

    for plistFile in glob.glob(f"{HOME}/Library/Preferences/*.plist"):
        processFile(plistFile)

    for root, _, files in os.walk(f"{HOME}/Library/Containers/"):
        for name in files:
            if name.endswith(".plist"):
                processFile(os.path.join(root, name))


# *****************************************************************************************
# delete junk from a list of file and folders
# *****************************************************************************************
def deleteFilesAndFolders():
    subprocess.run(
        ["killall", "Dock", "Finder", "recentsd"],
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
    )

    for pattern, keepRoot in ITEMS_TO_DELETE:
        for path in glob.glob(pattern):
            if os.path.isfile(path) and not os.path.islink(path):
                try:
                    os.unlink(path)
                except OSError:
                    pass
            else:
                removeTree(path, keepRoot)

    temp = os.environ.get("TMPDIR")
    if temp:
        removeTree(temp, 1)


# *****************************************************************************************
# Xcode settings
# *****************************************************************************************
def xcode():
    plistFile = f"{HOME}/Library/Preferences/com.apple.dt.Xcode.plist"
    writeDefaults(
        plistFile,
        "IDETemplateOptions",
        "-dict",
        "languageChoice",
        "Swift",
        "bundleIdentifierPrefix",
        "com.geedbla",
        "ORGANIZATIONNAME",
        "Gee Dbl A",
    )
    writeDefaults(plistFile, "NSNavLastRootDirectory", "-string", f"{HOME}/Developer/")


# *****************************************************************************************
# script main line
# *****************************************************************************************
if __name__ == "__main__":
    podcastapp()
    pixelmatorPro()
    texturePacker()
    BBEdit()

    plists()
    deleteFilesAndFolders()
    books()
    xcode()
    sublimeText()
    sublimeMerge()
PYTHON_CLEANUP

osascript <<END 2>/dev/null 1>&2
(*****************************************************************************************
 * clean  Mail
 ****************************************************************************************)
try
	tell application "Mail" to launch
	repeat while application "Mail" is not running
		delay 1
	end repeat
	delay 2
	tell application "System Events" to tell process "Mail"
		repeat
			try
				activate
				set frontmost to true
				click checkbox 1 of group 1 of window 1
				exit repeat
			end try
		end repeat
		click menu item "Erase Junk Mail" of menu 1 of menu bar item "Mailbox" of menu bar 1
		delay 1
		click button "Erase" of sheet 1 of window 1
		delay 1
		click menu item "In All Accounts…" of menu 1 of menu item "Erase Deleted Items" of menu 1 of menu bar item "Mailbox" of menu bar 1
		delay 1

		click button "Erase" of sheet 1 of window 1
		delay 1
		click menu item "Previous Recipients" of menu 1 of menu bar item "Window" of menu bar 1
		delay 1

		try
			if number of rows in table 1 of scroll area 1 of window 1 > 0 then
				delay 0.5
				keystroke tab
				delay 0.3
				keystroke "a" using {command down}
				delay 0.5
				tell window "Previous Recipients"
					click button "Remove From List"
				end tell
				delay 3
			end if
		end try
		keystroke "w" using {command down}
		delay 2
		try
			click menu item "Hide Sidebar" of menu 1 of menu bar item "View" of menu bar 1
			delay 1
		end try
		click menu item "Quit Mail" of menu 1 of menu bar item "Mail" of menu bar 1
	end tell
end try

(*****************************************************************************************
 * clean up Slack
 ****************************************************************************************)
try
	tell application "System Events"
		tell application "Slack" to activate
		tell process "Slack"
			repeat
				if (count of windows) > 0 then exit repeat
				delay 0.1
			end repeat

			delay 2.5
			tell application "Slack" to activate

			repeat with i from 1 to 9
				keystroke (i as string) using command down
				delay 0.5
				key code 53 using shift down
				delay 0.3
			end repeat

			keystroke "1" using command down
			delay 0.2
			tell application "Slack" to quit
		end tell
	end tell
end try

(*****************************************************************************************
 * clean Xcode
 ****************************************************************************************)
tell application "Xcode" to activate
delay 0.5

tell application "System Events" to tell process "Xcode"
	set done to false
	repeat while done = false
		try
			tell application "Xcode" to activate
			click menu item "Clear Menu" of menu of menu item "Open Recent" of menu of menu bar item "File" of menu bar 1
			set done to true
		end try
	end repeat
end tell

repeat while application "Xcode" is running
	delay 1
	tell application "Xcode" to quit
end repeat

(*****************************************************************************************
 * clean up Pastebot
 ****************************************************************************************)
try
	tell application "Pastebot" to activate
	delay 0.5
	tell application "System Events" to tell process "Pastebot"
		set frontmost to true
		try
			tell application "Pastebot" to activate
			click menu item "Clear Clipboard" of menu 1 of menu bar item "Edit" of menu bar 1
			delay 0.2
			try
				click button "Clear" of sheet 1 of window 1
			on error
				try
					click button "Clear" of window 1
				end try
			end try
			tell application "Pastebot" to quit
		end try
	end tell
end try

(*****************************************************************************************
 * clean up Finder windows
 ****************************************************************************************)
try
	tell application "Finder"
		-- Calculate centered window bounds
		set desktopBounds to bounds of window of desktop

		set windowX to round (((item 3 of desktopBounds) - 1100) / 2) rounding as taught in school
		set windowY to round (((item 4 of desktopBounds) - 1000) / 2) rounding as taught in school

		set finderBounds to {windowX, windowY, windowX + 1100, windowY + 1000}

		-- Snapshot window list before changing z-order
		set windowList to every Finder window

		repeat with aWindow in windowList
			activate

			-- Bring window to the front
			set index of aWindow to 1

			tell application "System Events"
				tell process "Finder"
					-- Select everything
					click menu item "Select All" of menu 1 of menu bar item "Edit" of menu bar 1

					delay 0.2

					-- Collapse all selected folders in list view
					key code 123 -- Left Arrow
				end tell
			end tell

			-- Resize and reposition window
			try
				set bounds of aWindow to finderBounds
			on error
				make new Finder window to home
				set bounds of front Finder window to finderBounds
			end try
		end repeat
	end tell

	-- Deselect All (⌥⌘A)
	tell application "Finder" to activate

	tell application "System Events"
		keystroke "a" using {command down, option down}
	end tell

	delay 0.1

end try

try
	tell application "System Events"
		tell process "Finder"
			click menu item "Clear Menu" of menu of menu item "Recent Items" of menu of menu bar item 1 of menu bar 1

			click menu item "Clear Menu" of menu of menu item "Recent Folders" of menu of menu bar item "Go" of menu bar 1
		end tell
	end tell
end try

(*****************************************************************************************
 * clean up DerivedData
 ****************************************************************************************)
set p to (system attribute "HOME" as string) & "/Library/Developer/Xcode/DerivedData"
try
	tell application "Finder" to delete ((POSIX file p) as alias)
	tell application "Finder" to empty trash
end try
tell application "System Events"
	set activeApp to name of first application process whose frontmost is true as string
	do shell script "Killall " & quoted form of activeApp
end tell
END

#*****************************************************************************************
# reset the iWork template chooser Recents - the list lives in iCloud key-value storage,
# so set the app's one-shot reset flag; it clears when the template chooser next opens
#*****************************************************************************************
for app in Pages Numbers Keynote; do
	defaults write "com.apple.$app" TSAOpenedTemplatesReset -bool YES
done

#*****************************************************************************************
# Notification Center clean up
#*****************************************************************************************
killall NotificationCenter 2>/dev/null
killall ControlCenter 2>/dev/null
killall usernoted 2>/dev/null
defaults delete com.apple.ncprefs 2>/dev/null
sudo find /private/var/folders -name com.apple.notificationcenter -exec rm -rf {} + &>/dev/null

#*****************************************************************************************
# clear the icon cache
#*****************************************************************************************
sudo find /private/var/folders/ \( -name com.apple.dock.iconcache -or -name com.apple.iconservices \) -exec rm -rfv {} \; &>/dev/null
sudo touch /Applications/* &>/dev/null

find "$HOME/Library/Application Support/com.stclairsoft.DefaultFolderX5/Default Set" ! -name "DefaultFolders.plist" -delete &>/dev/null

rm -rf "$HOME/Movies/Motion Templates" &>/dev/null
sudo find /private/ -type d -name "org.llvm*" -exec rm -rf {} \; &>/dev/null
sudo find /private/ -type d -name "com.apple.dt.Xcode" -exec rm -rf {} \; &>/dev/null

#*****************************************************************************************
# keep permissions in the /Applications folder good
#*****************************************************************************************
sudo chmod -R 775 /Applications/* &>/dev/null
sudo chown -R root:admin /Applications/* &>/dev/null
sudo xattr -cr /Applications/* &>/dev/null

CACHE="$(getconf DARWIN_USER_CACHE_DIR)"
sudo rm -rf "${CACHE}com.apple.DeveloperTools" &>/dev/null
sudo rm -rf "${CACHE}org.llvm.clang.$(whoami)/ModuleCache" &>/dev/null
sudo rm -rf "${CACHE}org.llvm.clang/ModuleCache" &>/dev/null
sudo find "$HOME/Library/Caches" -type d -name "com.apple.dt.*" -exec rm -rf {} \; &>/dev/null

DTMP=$(getconf DARWIN_USER_TEMP_DIR)
sudo find "$DTMP" -name "*.swift" -exec rm -rfv {} \; &>/dev/null
sudo find "$DTMP" -name "ibtool*" -exec rm -rfv {} \; &>/dev/null
sudo find "$DTMP" -name "*IBTOOLD*" -exec rm -rfv {} \; &>/dev/null
sudo find "$DTMP" -name "sources-*" -exec rm -rfv {} \; &>/dev/null
sudo find "$DTMP" -name "com.apple.test.*" -exec rm -rfv {} \; &>/dev/null

rm -rf "${DTMP}xcrun_db" &>/dev/null
/Applications/Xcode.app/Contents/Developer/usr/bin/simctl --set previews delete all &>/dev/null

printf "\ec\e[3J"
dscacheutil -flushcache &>/dev/null
sudo /usr/libexec/xpchelper --rebuild-cache &>/dev/null
sudo update_dyld_shared_cache -force &>/dev/null
sudo purge &>/dev/null

find "$HOME/Library/Developer" -type d -name "[A-Za-z0-9]* Device Logs" -exec rm -rfv {} \; &>/dev/null
while IFS= read -r envelope; do
	sqlite3 "$envelope" vacuum
done < <(find "$HOME/Library/Mail" -name "Envelope Index" 2>/dev/null)
sudo diskutil resetUserPermissions / "$(id -u)" &>/dev/null
#*****************************************************************************************
#  refresh Safari icons
#*****************************************************************************************
safari-restore-icons.sh &>/dev/null

#*****************************************************************************************
# clean the font cache
#*****************************************************************************************
if [[ $OCD_OPTION == "restart" ]] || [[ $OCD_OPTION == "off" ]]; then
	sudo atsutil databases -remove &>/dev/null
	atsutil server -shutdown &>/dev/null
	atsutil server -ping &>/dev/null
fi

mkdir -p "$HOME/Library/Developer/Xcode/UserData/xcdebugger"
cat <<"XCODE_BREAKPOINTS" >"$HOME/Library/Developer/Xcode/UserData/xcdebugger/Breakpoints_v2.xcbkptlist"
<?xml version="1.0" encoding="UTF-8"?>
<Bucket
   uuid = "UserGlobalBreakpointBucket"
   type = "2"
   version = "2.0">
   <Breakpoints>
      <BreakpointProxy
         BreakpointExtensionID = "Xcode.Breakpoint.SymbolicBreakpoint">
         <BreakpointContent
            uuid = "E29DF884-B98D-4E34-B697-EB011F81DBA2"
            shouldBeEnabled = "No"
            nameForDebugger = "AutolayoutBreakpoint"
            ignoreCount = "0"
            continueAfterRunningActions = "Yes"
            symbolName = "UIViewAlertForUnsatisfiableConstraints"
            moduleName = "">
            <Actions>
               <BreakpointActionProxy
                  ActionExtensionID = "Xcode.BreakpointAction.ShellCommand">
                  <ActionContent
                     command = "/opt/geedbla/scripts/wtf-autolayout.py"
                     arguments = "@(NSString *)[(id)$arg2 description]@"
                     waitUntilDone = "NO">
                  </ActionContent>
               </BreakpointActionProxy>
            </Actions>
            <Locations>
            </Locations>
         </BreakpointContent>
      </BreakpointProxy>
      <BreakpointProxy
         BreakpointExtensionID = "Xcode.Breakpoint.SwiftErrorBreakpoint">
         <BreakpointContent
            uuid = "D00820A6-4EEF-469A-AAA1-32E5314B9C3A"
            shouldBeEnabled = "No"
            ignoreCount = "0"
            continueAfterRunningActions = "No">
         </BreakpointContent>
      </BreakpointProxy>
   </Breakpoints>
</Bucket>
XCODE_BREAKPOINTS

[[ -n ${HISTFILE:-} ]] && rm -f "$HISTFILE" &>/dev/null
[[ -n ${XDG_CACHE_HOME:-} ]] && mkdir -p "$XDG_CACHE_HOME/zsh"

history -c 2>/dev/null
zoxide add ~/Developer/GeeDblA /opt/geedbla /opt/geedbla/scripts /opt/geedbla/lib

if [[ $OCD_OPTION == "" ]]; then
	finish
	python3 /opt/geedbla/scripts/startup-banner.py --dark
	osascript <<"END2" &>/dev/null
set volume output volume 40 with output muted --100%
set volume without output muted

(*****************************************************************************************
 * clean up desktop selection
 ****************************************************************************************)
tell application "System Events"
    tell application "Spotlight" to activate
    click group 1 of scroll area 1 of application process "Finder"
end tell
END2
else
	#*****************************************************************************************
	# Prepare for shutdown or restart
	#*****************************************************************************************
	nohup osascript <<"SHUTDOWN" >/dev/null 2>&1 &
tell application "System Events"
	set terminals to {"ghostty", "Terminal"}
	repeat with processName in terminals
		try
			do shell script "killall " & quoted form of processName
			delay 0.2
		end try
	end repeat
	if (system attribute "OCD_OPTION" as string) is equal to "off" then
		tell application "System Events" to shut down
	else
		tell application "System Events" to restart
	end if
end tell
SHUTDOWN
	disown
	exit 0

fi
