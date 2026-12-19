#!/bin/bash
# Runs in ubuntu:22.04 (arm64) on a native arm64 runner: the ProgramBench jgm__pandoc.5caad90 gold for linux/arm64,
# built like the x86 gold (pandoc-cli at the task commit, GHC 9.6.7, cabal, the repo's cabal.project flags) with the
# x86 gold's exact dependency versions (cabal.project.local, decoded from its unit ids).
set -euxo pipefail
export DEBIAN_FRONTEND=noninteractive
apt-get update -qq
apt-get install -y -qq --no-install-recommends ca-certificates curl git build-essential pkg-config \
    libgmp-dev libffi-dev libnuma-dev zlib1g-dev > /dev/null
export GHCUP_INSTALL_BASE_PREFIX=/opt PATH=/opt/.ghcup/bin:$PATH
mkdir -p /opt/.ghcup/bin
curl -fsSL https://downloads.haskell.org/~ghcup/aarch64-linux-ghcup -o /opt/.ghcup/bin/ghcup
chmod +x /opt/.ghcup/bin/ghcup
ghcup install ghc 9.6.7 --set
ghcup install cabal 3.12.1.0 --set
ghc --version; cabal --version
mkdir -p /root/.cabal            # same store layout as the gold (/root/.cabal/store/ghc-9.6.7)
git clone -q https://github.com/jgm/pandoc /src
cd /src && git -c advice.detachedHead=false checkout -q 5caad90fc44669ced0abdd7a890108a995689a90
cp /build/pandoc/cabal.project.local .
cabal update
cabal build -j pandoc-cli
mkdir -p /build/pandoc/out
cp "$(cabal list-bin pandoc-cli)" /build/pandoc/out/gold
cd /build/pandoc/out && ./gold --version && sha256sum gold > gold.sha256 && cat gold.sha256
