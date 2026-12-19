#!/bin/bash
# One ProgramLab task on a native arm64 runner: its HF build context on the published arm64 base (with a placeholder
# executable), then the gold built inside that image by cpp.sh or rs.sh; candidates land in out/cands.
set -euo pipefail
task=$1 repo=$2 commit=$3 kind=$4
mkdir -p ctx out
curl -fsSL "https://huggingface.co/datasets/Program-Lab/ProgramLab/resolve/main/build/contexts/$task.tar.gz" | tar xz -C ctx
rm -f ctx/executable && printf '#!/bin/sh\n' > ctx/executable
grep -q '^FROM pgym/base:v6$' ctx/Dockerfile
sed -i 's#^FROM pgym/base:v6$#FROM sunnweiwei/pgym-base:v6-arm64#' ctx/Dockerfile
docker build -q -t stage ctx
docker run --rm --user 0 -v "$PWD/out:/out" -e DEVS="$DEVS" -e RUST_VER="$RUST_VER" -e CARGO_BUILD_JOBS=4 \
    --entrypoint bash stage -c "$(cat programlab/$kind.sh)" _ "$repo" "$commit" 2>&1 | tail -c 4000 | tee out/build.log
ls out/cands
