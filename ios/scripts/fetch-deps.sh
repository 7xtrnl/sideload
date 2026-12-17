#!/usr/bin/env bash
# Fetch the open-source engine libraries into Dependencies/.
# SideSign: GPL-3.0 (signing, certificates, Apple Developer API, anisette)
# minimuxer: AGPL-3.0 (on-device device connection and app installation)
set -euo pipefail

cd "$(dirname "$0")/.."
mkdir -p Dependencies

clone_if_missing() {
  local name="$1" url="$2" branch="$3"
  if [ ! -d "Dependencies/$name/.git" ]; then
    echo "Cloning $name ($branch)..."
    git clone --depth 1 --branch "$branch" "$url" "Dependencies/$name"
  else
    echo "Using existing Dependencies/$name"
  fi
}

clone_if_missing SideSign https://github.com/SideStore/SideSign.git main
clone_if_missing minimuxer https://github.com/SideStore/minimuxer.git develop

echo "Dependencies are ready."
