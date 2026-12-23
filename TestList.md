# Test List

- [x] a zsh script keeps `$+commands[bat]` intact after formatting
- ~~a bash script is still reformatted by shfmt~~ (dropped: verified by hand)
- ~~a shebang-less .sh script is still formatted as bash~~ (dropped: verified by hand)
- [x] a .py file in the project is formatted by ruff format
- [ ] Python formatting is skipped without error when ruff is not on PATH
- [ ] a .py file in a nested subdirectory is formatted

## update-dots.sh: prune dot files removed from $HOME

- [x] a file deleted from a dot folder in $HOME is removed from the repo copy
- [x] a dot file deleted from $HOME is removed from the repo copy
- [x] a dot folder deleted from $HOME is removed from the repo copy
- [x] an ignored path already in the repo copy (e.g. .claude/skills) is kept
- [x] a dangling symlink in $HOME keeps its repo copy
- [x] a file deleted from the Xcode folder in $HOME is removed from the repo copy
- [ ] an excluded path in the Xcode repo copy (e.g. UserData/IB Support) is kept

## update-software.sh: update Ruby gems, pip packages, and npm globals

- [x] outdated gems are listed and `gem update` then `gem cleanup` run when confirmed
- [x] no gem update runs when `gem outdated` reports nothing
- [x] gem updates are skipped when gem is not installed
- ~~no gem update runs when the user declines~~ (dropped: confirm already guards the upgrade)
- [x] outdated pip packages are listed and upgraded with `pip3 install --upgrade <names>` when confirmed
- [x] no pip upgrade runs when `pip3 list --outdated` reports nothing
- [x] pip updates are skipped when pip3 is not installed
- ~~no pip upgrade runs when the user declines~~ (dropped: confirm already guards the upgrade)
- [x] outdated npm globals are listed and `npm update -g` runs when confirmed (`npm outdated -g` exits 1 when it finds any)
- [x] no npm update runs when `npm outdated -g` reports nothing
- [x] npm updates are skipped when npm is not installed
- ~~no npm update runs when the user declines~~ (dropped: confirm already guards the upgrade)
- [x] main runs the gem, pip, and npm updates

## get_sudo_password.sh: stop prompting at end of input

- [x] the prompt loop gives up with an empty password when stdin reaches EOF
- [x] a last line with no trailing newline is still tried as the password

## update-software.sh: --all approves every update

- [x] run with --all, outdated gems are updated with no answer on stdin
- [x] an unknown argument is reported and the script exits non-zero

## update-software.sh: update the macOS system Ruby gems too

- [x] outdated system gems are listed and `sudo /usr/bin/gem update` then `sudo /usr/bin/gem cleanup` run when confirmed
- [x] no system gem update runs when the system `gem outdated` reports nothing
- [x] system gem updates are skipped when the system gem is not installed
- [x] main runs the system gem update after the virtual environment gem update
- [x] with --all, system gems are updated without an answer on stdin

## update-software.sh: obtain sudo once and keep it alive for the whole run

- [x] start_sudo_keepalive validates sudo by feeding the get_sudo_password password to `sudo --validate --stdin`
- [x] start_sudo_keepalive starts a background loop that refreshes the timestamp with `sudo --non-interactive true`
- [x] cleanup stops the keep-alive loop
- [x] cleanup removes the Sparkle temp files under sudo without asking for the password again
- [x] update_cleanup repairs /Applications under sudo without asking for the password again
- [x] main obtains sudo before the first update runs
- [ ] start_sudo_keepalive warns when sudo rejects the password
- [x] a password beginning with -n or -e reaches sudo intact (echo swallows it)

## update-software.sh: system gems behind --system, RubyGems update for Homebrew Ruby

- [x] main skips the system gem update when run without --system
- [x] with --system, main runs the system gem update after the gem update
- [x] when confirmed, the Homebrew Ruby gem update runs `gem update --system` before `gem update`
- ~~with --system and --all, outdated system gems are updated without an answer on stdin~~ (dropped: covered by the --all system gem test and the --system main test)

## update-software.sh: only update system gems whose latest version suits the system Ruby

- [x] system_gem_compatible succeeds when the system Ruby satisfies the version's required Ruby version
- [x] system_gem_compatible fails when the version requires a newer Ruby than the system Ruby
- [x] system_gem_compatible fails when the version requires a newer RubyGems than the system's
- ~~system_gem_compatible fails when the version's details cannot be fetched~~ (dropped: already fails through pipefail and the JSON parse error)
- [x] system_gem_compatible treats a version with no ruby_version requirement as compatible
- ~~system_gem_compatible honors a compound requirement such as `>= 2.5, < 2.6`~~ (dropped: split(",") already handles it)
- ~~system_gem_compatible asks rubygems.org for the v2 details of the given gem version~~ (dropped: already requests that URL)
- [x] when confirmed, only the outdated system gems compatible with the system Ruby are passed to `sudo /usr/bin/gem update`
- [x] when no outdated system gem is compatible, no system gem update runs and none is listed

## safari-cleaner.py: keep the Microsoft sign-in cookies Copilot needs

- [x] a cookie on .login.microsoftonline.com is kept when the bookmark domains are just the whitelist
- [x] a cookie on copilot.com is kept when the bookmark domains are just the whitelist
- [ ] a cookie on a domain that is neither bookmarked nor whitelisted is dropped

## ocd-cleanup.py: remove junk plist keys through cfprefsd

- [x] a junk key at the top level of a plist is removed with `defaults delete`, and the other keys are kept
- ~~a plist with no junk keys gets no `defaults delete`~~ (dropped: defaults runs only inside the `if key in plist` check)
- [x] run as root under sudo, `defaults delete` runs as `$SUDO_USER`
- ~~a junk key nested under `values` is still removed~~ (dropped: unchanged code, and no plist on this Mac has a `values` dictionary)
- [x] a plist with a top-level junk key and a nested `values` junk key loses both
- ~~a junk key `defaults` fails to delete does not stop the run~~ (dropped: `check=False` already guards it)
- [x] podcastapp removes each `playState:` key with `defaults delete`
- [x] texturePacker removes each key containing `Users` with `defaults delete`
- [x] BBEdit removes its saved-bounds, gray-level, transform-panel, and checksum keys with `defaults delete`
- [x] books sets `BKRecentsLastCleared` with `defaults write -string`
- [x] xcode sets `IDETemplateOptions` with `defaults write -dict` and `NSNavLastRootDirectory` with `defaults write -string`
- [x] sublimeText sets `NSNavLastRootDirectory` with `defaults write -string`
- [x] sublimeMerge sets `NSNavLastRootDirectory` with `defaults write -string`

## read_key.sh: shared single-keypress prompt for strip-app.sh and update-software.sh

- [x] read_key prints only the first character of its input
- ~~read_key succeeds and prints nothing at end of input~~ (dropped: both callers capture it with `$(...)`, where `set -e` is off, so it already does)
- [x] on a terminal, strip-app.sh's try_quit_running quits the running app on a single `y` with no Return
- ~~read_key prints the prompt and the line break on stderr, not stdout~~ (dropped: `read -p` and `>&2` already do it)
- ~~read_key prints nothing after the key on stdout~~ (dropped: `printf '%s'` adds no newline, and `$(...)` strips one)
- ~~read_key keeps a space or backslash keypress~~ (dropped: both callers treat any other key as no)
- ~~read_key prints nothing when the key is Return~~ (dropped: `read` already takes it as the delimiter, and both callers treat an empty key as no)
- ~~sourcing read_key.sh leaves the shell options alone~~ (dropped: the file only defines a function)
- ~~a single `a`, `x`, `n` or Return, in either case, does what it did as a typed line~~ (dropped: the case arms and their actions are unchanged)
- ~~strip-app.sh reads the key from the terminal when stdin is redirected~~ (dropped: the read_key call redirects from /dev/tty)
- ~~with no terminal, the `ask` policy leaves the app running~~ (dropped: the have_tty guard is unchanged)
- ~~an app with no bundle identifier is left running~~ (dropped: quit_app is unchanged)

## bootstrap.sh: keep an existing Git config.local

- [x] an existing config.local in $HOME is kept when the home files are installed
- [x] config.local is installed when $HOME does not have one
- [ ] the home files install without error when the repo has no config.local
- [ ] other home files, such as .config/git/config, still replace the copies in $HOME
- [ ] a config.local at a deeper path, such as home/sub/.config/git/config.local, is still replaced
- [ ] decide what happens when config.local in $HOME is a dangling symlink

## bootstrap.sh: create the Python venv on the latest Homebrew Python

- [x] createPythonVenv runs `brew install python3`, then creates $PYTHON_VENV with `$(brew --prefix python3)/bin/python3 -m venv`
- ~~createPythonVenv stops before creating the venv when `brew install python3` fails~~ (dropped: `set -e` stops the script)
- [ ] main skips createPythonVenv when $PYTHON_VENV/pyvenv.cfg already exists

## claude-scrub.sh: strip the cached entries that name the account

- [x] the identity filter removes `trainingConsentSettledAt`
- [x] the identity filter removes `unusedLimitResetStatusCache`
- [x] the identity filter removes `privacyCheckupCache`
- [ ] the filter with no argument keeps `trainingConsentSettledAt`
- [ ] the filter with no argument keeps `unusedLimitResetStatusCache`
- [ ] the filter with no argument keeps `privacyCheckupCache`
- [x] the identity filter removes `lowerAutoWindowAskedOf`
- [x] the identity filter removes `lowerAutoWindowToldTo`
- [x] the identity filter removes `apiCreditLinkStatusCache`

## update-dots.sh: keep .claude.json out of the dotfiles repository

- [x] .claude.json in HOME is not copied into the repo copy
- [x] a .claude.json.backup file in HOME is not copied into the repo copy

## Move ~/.claude out of the dotfiles and into AI-Tools

- [x] update-ai-tools.sh publishes settings.json
- [x] update-ai-tools.sh publishes github-mcp-wrapper.sh
- [x] update-ai-tools.sh publishes plugins/installed_plugins.json with the home folder written as {{HOME}}
- [x] update-ai-tools.sh publishes settings.json with the home folder written as {{HOME}}
- [x] update-ai-tools.sh publishes plugins/known_marketplaces.json without lastUpdated and with the home folder written as {{HOME}}
- [x] update-dots.sh does not copy ~/.claude into the repo copy
- [x] installAITools installs settings.json with {{HOME}} expanded to the home folder
- [x] installAITools installs github-mcp-wrapper.sh as an executable
- [x] installAITools installs plugins/installed_plugins.json with {{HOME}} expanded
- [x] installAITools installs plugins/known_marketplaces.json with {{HOME}} expanded

## update-ai-tools.sh: leave the commit to the caller, as update-dots.sh does

- [x] a run rebuilds the working copy and leaves the changes uncommitted, pushing nothing
- [x] --package rebuilds the existing working copy without cloning
- [ ] --help prints the usage banner and exits 0
- [ ] a plain run whose clone fails leaves the existing working copy untouched and exits non-zero

## git-branches.sh: refuse a repository with no commits

- [x] in a repository with no commits the script exits non-zero, says to make an initial commit first, and creates no branches
- [ ] outside a git repository the script exits 1 with "Not inside a Git repository" on stderr
- [ ] in a repository with a commit the script creates main, develop and testflight and ends on develop
- [ ] a second run when the branches already exist reports them and succeeds

## Ignore and delete ~/.ruff_cache

- [x] ocd.sh deletes ~/.ruff_cache, folder included
- [x] update-dots.sh does not copy ~/.ruff_cache into the repo copy
- [x] the sync-mac.sh directory sync excludes .ruff_cache folders

## ocd.sh: clear Pixelmator Pro's last used document settings

- [x] pixelmatorPro removes each `lastUsed` key from Pixelmator Pro's preferences with `defaults delete`, and the other keys are kept
- [x] pixelmatorPro empties the Recents collection in Documents.library and deletes the presets it listed, keeping the other collections and presets
- ~~pixelmatorPro does nothing when the preferences file is missing or has none of the keys~~ (dropped: deleteKeysWithDefaults already guards both)
- ~~pixelmatorPro keeps a `lastUsed` key that is not one of the four~~ (dropped: the code matches the four exact names)
- ~~an unreadable collection, or a listed preset whose file is missing, does not stop the run~~ (dropped: readPlist and removeTree already guard both)

## generate-gitkeep.sh: leave folders git ignores alone

- [x] a folder git ignores gets no .gitkeep, and an empty folder git doesn't ignore still does
- [ ] outside a git repository every empty folder still gets a .gitkeep
- [ ] a folder argument in another repository follows that repository's ignore rules

## rebuild-ruby.sh: rebuild the rbenv Ruby on the latest release with the installed gems

- [x] installed_gems prints the names from `gem list`, skipping gems installed only as default gems
- [x] latest_ruby_version prints the newest stable x.y.z from `rbenv install -l`, ignoring jruby, mruby, truffleruby, and previews
- [x] main upgrades ruby-build, saves the gem list, uninstalls every `rbenv versions --bare` version, installs the latest, sets it global, installs the saved gems, and rehashes
- [x] main stops before uninstalling anything when the gem list cannot be read
- ~~main skips `gem install` when there are no gems to restore~~ (dropped: macOS xargs runs nothing on empty input, verified by hand)
- [x] main stops before uninstalling anything when no stable Ruby version is found
- ~~main stops before uninstalling anything when `rbenv install -l` fails~~ (dropped: the no-stable-version guard covers it)
- ~~main skips the uninstalls when no Ruby version is installed~~ (dropped: the uninstall loop reads empty input)
- [x] a rerun after a failed gem install reinstalls the gems saved before the failure
- [x] a rerun when rbenv has no Ruby left installs the saved gems and none of macOS's own, which `gem` then lists
- [x] a rerun after a failed rebuild goes ahead with the saved gems when the gem list cannot be read

## rebuild-python.sh: rebuild the Python venv on the latest Homebrew Python with the installed packages

- [x] installed_packages prints the names from `$VENV/bin/python3 -m pip list --format=freeze`, without versions and skipping pip
- [x] main saves the package list, runs `brew install python3`, recreates $VENV with `$(brew --prefix python3)/libexec/bin/python3 -m venv --clear`, and installs the saved packages with the new venv's pip
- [x] main stops before recreating the venv when the package list cannot be read
- ~~main stops before recreating the venv when `brew install python3` fails~~ (dropped: `set -e` stops the script)
- [x] a rerun after a failed package install reinstalls the packages saved before the failure
- [x] a rerun after a failed rebuild goes ahead with the saved packages when the package list cannot be read
- ~~a package uninstalled since the last finished rebuild is not brought back~~ (dropped: verified by hand)
- [x] main recreates $VENV with `$(brew --prefix python3)/bin/python3`, since Homebrew ships no `libexec/bin/python3`

## new-xcode-project.py: generate from the Xcode 27 JSON (project.xcproj) templates

- [x] a template with no Resources folder generates a project with no Assets.xcassets
- ~~a template with a Resources folder still gets Assets.xcassets unzipped into it~~ (dropped: verified by hand on the real templates)
- [x] the project name replaces the template name in a .xcscheme file, which has no copyright line
- [x] the project name replaces the template name in a .storyboard file, which has no copyright line
- [x] a project.xcproj, with or without a copyright line, gets the company as `"organization"`, the project name as every `"INFOPLIST_KEY_CFBundleDisplayName"` (added next to `"GENERATE_INFOPLIST_FILE": "YES"` when missing), and the bundle identifier as the `"PRODUCT_BUNDLE_IDENTIFIER"` of the app
- [x] every script header in a project.xcproj gets a new Created time, an empty Modified, and the current year and company in its copyright line
- [x] with --inFileLicense, each copyright line in a project.xcproj script array becomes one JSON string per license line, and the file stays valid JSON apart from trailing commas
- [x] test targets in a project.xcproj get the bundle identifier followed by their own `Tests` or `UITests` suffix, even when the project's name itself ends in Tests; the app target gets it unchanged
- [x] a bundle identifier of three or more parts, with uppercase letters, digits and hyphens, such as `com.acme-tools.MyApp2`, is accepted on the command line
- [x] a bundle identifier of two parts, such as `com.acme`, is reported as an `Invalid bundle identifier` and the script exits non-zero
- [x] a company name with non-English letters, such as `株式会社 Müller`, is written in Latin letters in the generated bundle identifier (`com.zhushihuishemuller.Demo`)
- [x] a bundle identifier given with non-English letters, such as `com.株式会社-müller.МоёApp`, is converted to Latin letters (`com.zhushihuishe-muller.MoeApp`)
- [x] a company name with nothing to make an identifier from, such as `★★`, is reported with a request to give the bundle identifier, and the script exits non-zero

## templates/Xcode/_Files/BuildEnv: read settings from Xcode 27 projects

- [x] ci.sh takes the supported platforms and macOS deployment target from `xcodebuild -showBuildSettings -json`, not from project.pbxproj
- [x] ci.sh exits non-zero when the iOS tests fail and the macOS tests pass, and still runs the macOS tests
- [x] ci.sh prints an error and exits non-zero when xcodebuild can't read the build settings
- [x] ci.sh runs the macOS tests when the runner's macOS equals the deployment target
- [x] ci.sh prints an error and exits non-zero when no platform was tested, as for a macOS-only project on an older macOS
- [x] export-github-secrets.sh takes the bundle ID and team ID from project.xcproj

## scripts/reset-dates.py: Xcode 27 project files

- [x] every script header in a project.xcproj gets a new Created time, an empty Modified and the new copyright line, with the quotes and commas around them intact
- [x] a project.xcproj gets the company as `"organization"` when its organization is a known one, even with no copyright line in the file or with someone else's copyright line first

## Xcode templates: TestFlight workflow and ci.sh simulator

- [x] increment-build-number.sh raises every build number in project.xcproj by one in Release and TestFlight builds
- [x] ci.sh tests on a simulator when a physical iPhone is listed before the simulators
- [x] testflight.yaml archives for macOS when the project doesn't support iOS
- [x] testflight.yaml archives the project's first scheme when no scheme has the project's name

## Xcode templates: beta icon backups and App Store workflow

- [x] restore-stamped-icon.sh deletes the icon backups once the icons are back in the project
- [x] stamp-beta-version.sh exits 0 without waiting for input when the project has no tvOS icons
- [x] stamp-beta-version.sh puts the original icons back first when an interrupted build left its backups
- [x] app-store-release.yaml archives for macOS when the project doesn't support iOS
- [x] app-store-release.yaml archives the project's first scheme when no scheme has the project's name
- [x] stamp-beta-version.sh stamps the app icons, run by /bin/sh as Xcode does
- [x] stamp-beta-version.sh stamps the front layers and top shelf images of the tvOS icons, run by /bin/sh as Xcode does
- [x] the Xcode templates stamp the icons before Xcode compiles them into the app
- [x] stamp-beta-version.sh fails the build and names the icon when an app or tvOS icon can't be stamped
