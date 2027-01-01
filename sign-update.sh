#!/bin/sh
# Signs the packed app, as `Shrike-<version>.zip.sig`: installed copies take no update
# without it. The private key is in SHRIKE_UPDATE_SIGNING_KEY, and the public one in
# app/update_key.h has to belong to it. With "public" it prints what goes in there.
set -eu
here=$(cd "$(dirname "$0")" && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
trap 'exit 1' HUP INT TERM
cc -std=c17 -O2 -Wall -Wextra -I "$here/app" -o "$tmp/sign" "$here/app/sign_update.c" "$here/app/monocypher/monocypher.c" "$here/app/monocypher/monocypher-ed25519.c"
case "${1:-}" in
    public) "$tmp/sign" public ;;
    ?*) "$tmp/sign" sign "$1" > "$tmp/sig" && mv "$tmp/sig" "$1.sig" && echo "Signed $1" ;;
    *) echo "Use it as: $0 ZIP | public" >&2; exit 2 ;;
esac
