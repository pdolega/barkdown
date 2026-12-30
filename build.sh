#!/bin/sh
# `blood build` with the same arguments, for a program that knows which build it
# is. With "released" before them it may call itself a released one, if it is
# made from the tag of its version and nothing else.
set -eu
cd "$(dirname "$0")"
may_release=no
if [ "${1:-}" = released ]; then may_release=yes; shift; fi
blood=$(command -v blood || echo "$HOME/.blood/bin/blood")
version=$(sed -n 's/^ *version: "\(.*\)".*/\1/p' package.blood)
date=$(date +%Y-%m-%d)

# A copy without its history, like a downloaded one, knows no commit.
commit= number= changes= released=no
if [ "$(git rev-parse --show-toplevel 2>/dev/null)" = "$(pwd -P)" ] && git rev-parse -q --verify HEAD >/dev/null; then
    commit=$(git rev-parse --short=12 HEAD)
    number=$(git rev-list --count HEAD)
    changes=$(git status --porcelain --untracked-files=normal)
fi
if [ $may_release = yes ]; then
    if [ -z "$commit" ]; then why="there is no Git history"
    elif [ -n "$changes" ]; then why="there are changes that are not committed"
    elif [ "$(git rev-parse --is-shallow-repository)" = true ]; then why="the Git history is cut short, so the build number is not known"
    elif [ "$(git rev-parse -q --verify "refs/tags/v$version^{commit}")" != "$(git rev-parse HEAD)" ]; then why="this is not the commit of the tag v$version"
    else released=yes
    fi
    [ $released = yes ] || echo "Not a released build but a source build: $why" >&2
fi
[ -z "$changes" ] || commit="$commit + changes"

# Gone afterwards, so that no later build takes it for its own.
info=app/build_info.h
trap 'rm -f "$info"' EXIT
trap 'exit 1' HUP INT TERM
echo "#define BARKDOWN_BUILD \"$released|$version|$number|$commit|$date\"" > "$info"
"$blood" build "$@"
