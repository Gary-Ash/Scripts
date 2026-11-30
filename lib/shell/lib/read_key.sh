#!/usr/bin/env bash
#*****************************************************************************************
# read_key.sh
#
# This routine will prompt the user for a single keypress, without waiting for Return, and
# print the key on stdout.  The prompt and the line break after the key go to stderr, so a
# caller can capture the key; one that needs the terminal itself redirects stdin and
# stderr to /dev/tty.
#
# This file is sourced, so it deliberately does not set shell options - doing so would
# change the behaviour of whatever script pulled it in.
#
# Author   :  Gary Ash <gary.ash@icloud.com>
# Created  :  29-Nov-2026  9:21pm
# Modified :
#
# Copyright © 2026 By Gary Ash All rights reserved.
#*****************************************************************************************

read_key() {
	local key
	read -r -n 1 -p "$1" key
	printf '\n' >&2
	printf '%s' "$key"
}
