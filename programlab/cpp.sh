set -uo pipefail
for i in 1 2 3; do git clone -q "https://github.com/$1" /src && break; rm -rf /src; sleep 10; done
cd /src && { git -c advice.detachedHead=false checkout -q "$2" 2>/dev/null ||
  { git fetch -q origin "$2" && git -c advice.detachedHead=false checkout -q FETCH_HEAD; } ||
  { git fetch -q origin "+refs/pull/*/head:refs/pr/*" && git -c advice.detachedHead=false checkout -q "$2"; }; } || exit 2
git submodule update -q --init --recursive 2>/dev/null || true
[ "${NOGIT:-}" = 1 ] && rm -rf .git  # the x86 gold was built from a tree without git (no describe in its version)
name=$(basename "$1" | tr A-Z a-z)
# the task image has the gold's runtime libraries; their headers (DEVS: libfoo12 -> libfoo12-dev | libfoo-dev)
if [ -n "${DEVS:-}" ]; then
  apt-get update -qq >/dev/null 2>&1
  for p in $DEVS; do apt-get install -y -qq --no-install-recommends $p >/dev/null 2>&1; done
fi
[ -z "${BUILD_DIR:-}" ] || cd "$BUILD_DIR"  # the x86 gold's project inside a multi-project repo (rgf: RGF/)
# the CMake build makes only a library (cava: cavacore); unchanged to git, so `git describe --dirty` stays clean
[ "${AUTOTOOLS:-}" = 1 ] && rm -f CMakeLists.txt && { git update-index --assume-unchanged CMakeLists.txt 2>/dev/null || true; }
touch /tmp/mark; sleep 1
J=-j16
root=; for f in CMakeLists.txt meson.build configure configure.ac autogen.sh Makefile makefile; do [ -e "$f" ] && root=1; done
if [ -z "$root" ]; then  # no build at the top (xdelta3/): the shallowest directory that has one
  top=$(find . -mindepth 2 \( -name CMakeLists.txt -o -name configure.ac -o -name Makefile \) -not -path './.git/*' |
        awk -F/ '{print NF, $0}' | sort -n | head -1 | cut -d' ' -f2)
  [ -z "$top" ] || cd "$(dirname "$top")"
fi
# BUILD [static]: configure + build; "static" links the project's own libraries in (the task image installs only
# /workspace/executable), used only when the default build's programs need a library the image lacks
build() {
  local st=${1:-} cmf= cff= msf= bd=build
  [ -n "$st" ] && { cmf=-DBUILD_SHARED_LIBS=OFF; cff=--disable-shared; msf=-Ddefault_library=static; bd=build-static;
                    make distclean >/dev/null 2>&1; }
  cm() { cmake -S . -B $bd -DCMAKE_BUILD_TYPE=Release -DBUILD_TESTING=OFF $cmf ${CMAKE_FLAGS:-} >/tmp/log 2>&1 && cmake --build $bd $J >>/tmp/log 2>&1; }
  if [ -f CMakeLists.txt ]; then  # the image's cmake can be older than the project asks for: a newer one from PyPI
    cm || { grep -q "or higher is required" /tmp/log && pip3 install -q cmake >/dev/null 2>&1 && hash -r && rm -rf $bd && cm; }
  elif [ -f meson.build ]; then (command -v meson || pip3 install -q meson ninja) >/dev/null 2>&1; meson setup $bd --buildtype=release $msf ${MESON_FLAGS:-} >/tmp/log 2>&1 && ninja -C $bd >>/tmp/log 2>&1
  elif [ -x configure ]; then ./configure $cff ${CONFIGURE_FLAGS:-} >/tmp/log 2>&1 &&  # a fresh clone makes every generated file look stale
    make $J ACLOCAL=true AUTOCONF=true AUTOMAKE=true AUTOHEADER=true >>/tmp/log 2>&1
  elif [ -f autogen.sh ]; then sh autogen.sh >/tmp/log 2>&1 && ./configure $cff ${CONFIGURE_FLAGS:-} >>/tmp/log 2>&1 && make $J >>/tmp/log 2>&1
  elif [ -f configure.ac ]; then autoreconf -fi >/tmp/log 2>&1 && ./configure $cff ${CONFIGURE_FLAGS:-} >>/tmp/log 2>&1 && make $J >>/tmp/log 2>&1
  else make $J >/tmp/log 2>&1; fi
}
# EXPORT PREFIX: every executable the build made that runs here goes out; cpp() keeps the one most like the x86 gold.
# Prints how many could not load a library.
export_bins() {
  local missing=0 f
  for f in $(find . -type f -newer /tmp/mark -perm -u+x ! -name '*.so*' ! -name '*.sh' ! -name '*.py' -not -path '*/CMakeFiles/*' -not -path '*/meson-private/*'); do
    head -c 4 "$f" | tail -c 3 | grep -q ELF || continue
    if [ "$(ldd "$f" 2>/dev/null | grep -c "not found")" -gt 0 ]; then missing=$((missing + 1)); continue; fi  # no -q: pipefail
    cp "$f" "/out/cands/$1$(printf %s "${f#./}" | tr / @)"
  done
  echo $missing
}
mkdir -p /out/cands
if [ "${STATIC:-}" = 1 ]; then  # the x86 gold carries the project's own library (the image installs no .so of it)
  build static; status=$?; missing=$(export_bins static@)
else
  build; status=$?
  missing=$(export_bins "")
  if [ "$missing" -gt 0 ]; then build static; status=$?; missing=$(export_bins static@); fi
fi
ls /out/cands | grep -q . || { tail -c 1500 /tmp/log; echo "build status $status, no executable"; exit 3; }
echo "build status $status"
