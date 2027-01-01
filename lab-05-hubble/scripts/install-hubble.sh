#!/usr/bin/env bash
# Installs the official Hubble CLI locally for Linux without sudo.
set -euo pipefail
if command -v hubble >/dev/null; then hubble version; exit 0; fi
[[ "$(uname -s)" == Linux ]] || { echo 'Use the Linux version of this lab.' >&2; exit 1; }
case "$(uname -m)" in
  x86_64) arch=amd64 ;;
  aarch64|arm64) arch=arm64 ;;
  *) echo 'Expected x86_64 or arm64' >&2; exit 1 ;;
esac
dest="$HOME/.local/bin/hubble"
if [[ -e "$dest" || -L "$dest" ]]; then
  echo "Already present at $dest. Add its folder to PATH." >&2
  exit 1
fi
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
cd "$tmp"
version=$(curl -fsSL https://raw.githubusercontent.com/cilium/hubble/main/stable.txt)
[[ "$version" =~ ^v[0-9]+\.[0-9]+\.[0-9]+$ ]] || { echo "Unexpected version" >&2; exit 1; }
archive="hubble-linux-$arch.tar.gz"
base="https://github.com/cilium/hubble/releases/download/$version"
curl -fsSLO "$base/$archive"
curl -fsSLO "$base/$archive.sha256sum"
sha256sum --check "$archive.sha256sum"
tar -xzf "$archive" hubble
mkdir -p "$HOME/.local/bin"
install -m 0755 hubble "$dest"
"$dest" version
