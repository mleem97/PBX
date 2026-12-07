#!/bin/sh
# Fetch and verify the source archive before any build step can unpack it.
set -eu

fail() { printf '%s\n' "$*" >&2; exit 1; }
major=${1:-}
override=${2:-}
case "$major" in ''|*[!0-9]*) fail 'Expected a numeric Asterisk major version.' ;; esac

prefix=https://downloads.asterisk.org/pub/telephony/asterisk
archive=${override:-$prefix/asterisk-$major-current.tar.gz}
case "$archive" in
  "$prefix/asterisk-$major-current.tar.gz") exact= ;;
  "$prefix/releases/asterisk-$major."*.tar.gz)
    exact=${archive##*/}
    printf '%s\n' "$exact" | grep -Ex "asterisk-$major\.[0-9]+\.[0-9]+\.tar\.gz" >/dev/null ||
      fail 'Unsupported Asterisk release URL.'
    ;;
  *) fail 'Use an HTTPS Asterisk source URL from downloads.asterisk.org.' ;;
esac

tmp=$(mktemp -d .asterisk-download.XXXXXXXX)
trap 'rm -rf -- "$tmp"' EXIT
trap 'exit 1' HUP INT TERM
download() {
  curl -q --fail --silent --show-error --location --proto '=https' --proto-redir '=https' \
    --max-redirs 3 --connect-timeout 15 --max-time 300 --output "$2" "$1"
}

download "${archive%.tar.gz}.sha256" "$tmp/source.sha256"
digest=$(awk -v exact="$exact" -v major="$major" '
  NR == 1 && NF == 2 && length($1) == 64 && $1 ~ /^[[:xdigit:]]+$/ {
    file = $2
    sub(/^\*/, "", file)
    pattern = "^asterisk-" major "\\.[0-9]+\\.[0-9]+\\.tar\\.gz$"
    current = "asterisk-" major "-current.tar.gz"
    if ((exact != "" && file == exact) || (exact == "" && (file == current || file ~ pattern)))
      digest = tolower($1)
  }
  END { if (NR != 1 || digest == "") exit 1; else print digest }
' "$tmp/source.sha256") || fail 'Invalid or mismatched Asterisk SHA-256 metadata.'

download "$archive" "$tmp/asterisk.tar.gz"
printf '%s  %s\n' "$digest" "$tmp/asterisk.tar.gz" | sha256sum -c -
mv -- "$tmp/asterisk.tar.gz" asterisk.tar.gz
