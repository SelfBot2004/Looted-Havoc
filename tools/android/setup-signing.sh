#!/usr/bin/env bash
# Create once on a trusted device. Private material never goes into the checkout.
set -euo pipefail
umask 077
command -v keytool >/dev/null || { printf '%s\n' 'Install Java (keytool) before running this.' >&2; exit 1; }
base="${XDG_DATA_HOME:-$HOME/.local/share}/looted-havoc-signing"
if [ -L "$base" ]; then printf '%s\n' 'Refusing to use a symbolic link for signing storage.' >&2; exit 1; fi
mkdir -p -- "$base"; chmod 700 "$base"
key="$base/looted-havoc.p12"
if [ -e "$key" ] || [ -L "$key" ]; then
  printf '%s\n' 'Existing signing key kept. Make a secure backup and reuse it for updates.'
  exit 0
fi
( set -C; printf '%s\n' "$$" > "$base/.create-lock" ) 2>/dev/null || { echo 'Another signing setup is in progress.' >&2; exit 1; }
temp="$(mktemp -d "$base/.new.XXXXXX")"
trap 'rm -rf -- "$temp"; rm -f -- "$base/.create-lock"' EXIT
printf '%s\n' 'Choose a new keystore password. Do not send it in chat or store it in Git.'
keytool -genkeypair -storetype PKCS12 -keystore "$temp/looted-havoc.p12" -alias looted-havoc -keyalg RSA -keysize 3072 -validity 10000 -dname 'CN=Looted Havoc Android'
[ -s "$temp/looted-havoc.p12" ]
chmod 600 "$temp/looted-havoc.p12"
if [ -e "$key" ] || [ -L "$key" ]; then printf '%s\n' 'Existing key was not replaced.' >&2; exit 1; fi
mv -n -- "$temp/looted-havoc.p12" "$key"
[ ! -e "$temp/looted-havoc.p12" ] || { printf '%s\n' 'Existing key was not replaced.' >&2; exit 1; }
printf '%s\n' 'Signing key created on this device. Back up the encrypted keystore securely, and keep its password separately.'
