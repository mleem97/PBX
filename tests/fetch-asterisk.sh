#!/bin/sh
set -eu
fetch=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)/scripts/fetch-asterisk.sh
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
cd "$tmp"
mkdir bin
export FIXTURE_DIR="$tmp"
printf 'synthetic Asterisk archive\n' > archive
digest=$(sha256sum archive | cut -d' ' -f1)
cat > bin/curl <<'CURL'
#!/bin/sh
set -eu
[ "$1" = -q ]
printf '%s\n' "$*" >> "$FIXTURE_DIR/requests"
proto=no
redirect=no
out=
url=
while [ "$#" -gt 0 ]; do
  case "$1" in
    --proto) [ "$2" = '=https' ]; proto=yes; shift ;;
    --proto-redir) [ "$2" = '=https' ]; redirect=yes; shift ;;
    --output) out=$2; shift ;;
    https://*) url=$1 ;;
  esac
  shift
done
[ "$proto" = yes ] && [ "$redirect" = yes ] && [ -n "$out" ]
case "$url" in
  *.sha256) cp "$FIXTURE_DIR/metadata" "$out" ;;
  *.tar.gz) cp "$FIXTURE_DIR/archive" "$out" ;;
  *) exit 20 ;;
esac
CURL
chmod +x bin/curl
PATH="$tmp/bin:$PATH"; export PATH
prefix=https://downloads.asterisk.org/pub/telephony/asterisk
reset() { rm -f asterisk.tar.gz requests; }
reject() {
  label=$1; shift
  if sh "$fetch" "$@" >log 2>&1 || [ -f asterisk.tar.gz ]; then
    printf 'FAIL %s\n' "$label" >&2; exit 1
  fi
  printf 'PASS %s\n' "$label"
}
printf '%s  asterisk-22.12.0.tar.gz\n' "$digest" >metadata
sh "$fetch" 22
cmp archive asterisk.tar.gz
grep -F '/asterisk-22-current.sha256' requests >/dev/null
printf 'PASS current alias with versioned checksum filename\n'
reset
printf '%s *asterisk-18.26.4.tar.gz\n' "$digest" >metadata
sh "$fetch" 18 "$prefix/releases/asterisk-18.26.4.tar.gz"
cmp archive asterisk.tar.gz
grep -F '/releases/asterisk-18.26.4.sha256' requests >/dev/null
printf 'PASS exact stable release and binary checksum marker\n'
reset
reject 'plain HTTP rejected before a fetch' 18 "http://${prefix#https://}/releases/asterisk-18.26.4.tar.gz"
[ ! -f requests ]
reject 'non-upstream origin rejected before a fetch' 22 https://example.invalid/asterisk-22-current.tar.gz
[ ! -f requests ]
reject 'wrong major in override rejected' 22 "$prefix/releases/asterisk-18.26.4.tar.gz"
[ ! -f requests ]
printf '%s  asterisk-22.12.0.tar.gz\n' "$digest" >metadata
reject 'cross-major checksum filename rejected' 21
if grep -E '\.tar\.gz$' requests >/dev/null; then exit 1; fi
reset
printf '%s  asterisk-22.12.0.tar.gz\n%s  asterisk-22.12.0.tar.gz\n' "$digest" "$digest" >metadata
reject 'multi-record checksum rejected' 22
if grep -E '\.tar\.gz$' requests >/dev/null; then exit 1; fi
reset
printf '%064d  asterisk-22.12.0.tar.gz\n' 0 >metadata
reject 'digest mismatch rejected before exposing archive' 22
grep -E '\.tar\.gz$' requests >/dev/null
