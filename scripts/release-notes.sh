#!/usr/bin/env bash
# Prints what the update window shows for a release, as Markdown:
# release-notes/<version>.md if someone wrote one, otherwise the pull request
# titles GitHub collected (on stdin), without the ones users don't notice.
#
# usage: scripts/release-notes.sh <version> < generated-notes.md
set -euo pipefail

written="$(cd "$(dirname "$0")/.." && pwd)/release-notes/$1.md"
if [[ -s "$written" ]]; then
  cat "$written"
  exit
fi

perl -ne '
  last if /^## New Contributors/;
  next unless /^\* /;
  next if /^\* (docs|ci|chore|test|build|refactor)(\([^)]*\))?!?: /;
  s/ by \@\S+ in https:\S+\s*$/\n/;
  s/^\* (feat|feature|fix|perf)(\([^)]*\))?!?: /* /;
  s/^\* (.)/"- " . uc $1/e;
  print; $any = 1;
  END { print "- Small fixes and improvements.\n" unless $any }
'
