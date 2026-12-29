#!/bin/bash
# Builds the Linux release zip in a throwaway container.
# Usage: tools/build-linux.sh <version> <sourcemod source checkout> <folder with spcomp64 and include/>
set -euo pipefail
version=$1 sourcemod=$(realpath "$2") compiler=$(realpath "$3")
root=$(cd "$(dirname "$0")/.." && pwd)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
git -C "$root" archive HEAD | tar -x -C "$work"
sed -i "s/#define INVSIM_VERSION \"1.0.0\"/#define INVSIM_VERSION \"$version\"/" "$work/scripting/inventorysimulator/constants.sp"
sed -i "s/#define SMEXT_CONF_VERSION       \"1.0.0\"/#define SMEXT_CONF_VERSION       \"$version\"/" "$work/extensions/inventorysimulator/sdk/smsdk_config.h"
grep -q "INVSIM_VERSION \"$version\"" "$work/scripting/inventorysimulator/constants.sp"
grep -q "SMEXT_CONF_VERSION .*\"$version\"" "$work/extensions/inventorysimulator/sdk/smsdk_config.h"

# A CS:GO client asks for <file>.bz2 first: having it saves every player one
# request per file.
bzip2 -k9 "$work"/materials/inventorysimulator/sprays/*.vmt

docker build -q -t csgo-inventory-build - >/dev/null <<'D'
FROM debian:bookworm-slim
RUN apt-get update -qq && apt-get install -y -qq --no-install-recommends g++-multilib make zip ca-certificates >/dev/null
D
docker run --rm --network none -u "$(id -u):$(id -g)" \
  -v "$work:/src" -v "$sourcemod:/sm:ro" -v "$compiler:/spcomp:ro" -w /src csgo-inventory-build \
  sh -c "make extension SOURCEMOD=/sm && make archive SPCOMP=/spcomp/spcomp64 VERSION=$version"
mkdir -p "$root/build"
cp "$work/build/InventorySimulator-v$version-linux.zip" "$root/build/"
sha256sum "$root/build/InventorySimulator-v$version-linux.zip"
