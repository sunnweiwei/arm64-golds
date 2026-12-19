set -uo pipefail
for i in 1 2 3; do git clone -q "https://github.com/$1" /src && break; rm -rf /src; sleep 10; done
cd /src && { git -c advice.detachedHead=false checkout -q "$2" 2>/dev/null ||
  { git fetch -q origin "$2" && git -c advice.detachedHead=false checkout -q FETCH_HEAD; } ||
  { git fetch -q origin "+refs/pull/*/head:refs/pr/*" && git -c advice.detachedHead=false checkout -q "$2"; }; } || exit 2
git submodule update -q --init --recursive 2>/dev/null || true
rm -rf .git
[ -f Cargo.toml ] || cd "$(dirname "$(find . -name Cargo.toml -not -path './target/*' | awk '{print length, $0}' | sort -n | head -1 | cut -d' ' -f2)")"
if [ -n "${DEVS:-}" ]; then
  apt-get update -qq >/dev/null 2>&1
  for p in $DEVS; do apt-get install -y -qq --no-install-recommends $p >/dev/null 2>&1; done
fi
rustup -q toolchain install "$RUST_VER" --profile minimal >/dev/null 2>&1
used=
for tc in "+$RUST_VER" "" +stable; do
  [ "$tc" = +stable ] && rustup -q toolchain install stable --profile minimal >/dev/null 2>&1
  for lock in --locked ""; do
    cargo $tc build --release $lock -q 2>/tmp/err && { used="$tc $lock"; break 2; }
    [ -s /tmp/err1 ] || cp /tmp/err /tmp/err1
  done
done
[ -n "$used" ] || { tail -c 1000 /tmp/err1; echo "-- last attempt:"; tail -c 500 /tmp/err; exit 2; }
mkdir -p /out/cands
for f in $(find target/release -maxdepth 1 -type f -perm -u+x ! -name '*.d' ! -name '*.so'); do cp "$f" /out/cands/; done
ls /out/cands | grep -q . || { echo "no binary"; exit 3; }
echo "build status 0 (toolchain $used)"
