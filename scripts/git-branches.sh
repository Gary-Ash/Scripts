#!/usr/bin/env bash
set -euo pipefail
#*****************************************************************************************
# git-branches.sh
#
# Setup my project branches i normally use: main, develop, testflight
#
# Author   :  Gary Ash <gary.ash@icloud.com>
# Created  :   9-Dec-2026  8:13pm
# Modified :   9-Dec-2026  8:35pm
#
# Copyright © 2026 By Gary Ash All rights reserved.
#*****************************************************************************************

# Ensure we're in a git repository
git rev-parse --git-dir >/dev/null 2>&1 || {
	echo "Error: Not inside a Git repository."
	exit 1
}

# Branches need a commit to point at
git rev-parse --verify --quiet HEAD >/dev/null || {
	echo "Error: Repository has no commits. Make an initial commit first." >&2
	exit 1
}

# Create main if it doesn't exist
if ! git show-ref --verify --quiet refs/heads/main; then
	git branch main
	echo "Created branch: main"
else
	echo "Branch already exists: main"
fi

# Create develop from current HEAD and switch to it
if ! git show-ref --verify --quiet refs/heads/develop; then
	git checkout -b develop
	echo "Created and switched to: develop"
else
	git checkout develop
	echo "Switched to existing branch: develop"
fi

# Create testflight from develop
if ! git show-ref --verify --quiet refs/heads/testflight; then
	git branch testflight
	echo "Created branch: testflight"
else
	echo "Branch already exists: testflight"
fi

echo
echo "Current branch: $(git branch --show-current)"
