#!/bin/bash
# Cross-compile the wxWidgets hello-world for SPARC Solaris 7.
#
# Runs inside the sparc-userland-build container. Uses common.sh to
# prepare a writable sysroot, ensure_staged the wxWidgets dep chain,
# then drives sparc-sun-solaris2.7-g++ via the staged wx-config.
#
# Invoke from the repo root:
#   docker compose \
#     -f cross-build-userland/docker-compose.yml \
#     -f local-dev/compose.override.yml \
#     run --rm --entrypoint /bin/bash userland-build \
#     /opt/cross-build-userland/packages/wxwidgets/test/build-hello.sh
#
# Output: ./hello (a SPARC Solaris 7 ELF) inside the container, copied
# to ${OUTPUT}/hello on the host (cross-build-userland/output/hello).

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"

# Source the build infrastructure for SYSROOT/PREFIX/CC/CXX vars and
# the prepare_sysroot / ensure_staged helpers.
PACKAGES_DIR="/opt/cross-build-userland/packages"
# shellcheck source=/dev/null
source /opt/cross-build-userland/common.sh

prepare_sysroot

ensure_staged \
    libsolcompat libgcc libstdcxx zlib libpng libjpeg expat \
    libiconv libffi gettext libxrender pixman fribidi freetype2 \
    fontconfig glib libxft harfbuzz cairo pango wxwidgets

# wxWidgets installs `bin/wx-config` as a symlink pointing at
# /opt/sst/lib/wx/config/<target-tuple> (an absolute target path).
# The link in the staged sysroot dangles because the install prefix
# is /opt/sst but our prefix root is ${SYSROOT}/opt/sst. Invoke the
# real config script directly, then patch its --cxxflags / --libs
# output to point includes and -L paths through ${SYSROOT}.
WX_CONFIG_REAL="${SYSROOT}${PREFIX}/lib/wx/config/sparc-sun-solaris2.7-x11univ-unicode-static-3.0"
[ -x "${WX_CONFIG_REAL}" ] \
    || { echo "wx-config target missing: ${WX_CONFIG_REAL}"; ls "${SYSROOT}${PREFIX}/lib/wx/config/" 2>&1; exit 1; }

cd "${SCRIPT_DIR}"
# wx-config emits absolute paths under --prefix=/opt/sst. Some of them
# come pre-prefixed (pkg-config sysroot rewrite for pango/cairo deps)
# and some don't (wxWidgets' own -I/-L flags). Normalize both to a
# single sysroot prefix: strip any existing one, then prepend ours.
fix_paths() { sed "s|${SYSROOT}/opt/sst/|/opt/sst/|g; s|/opt/sst/|${SYSROOT}/opt/sst/|g"; }
CXXFLAGS="$("${WX_CONFIG_REAL}" --cxxflags | fix_paths) --sysroot=${SYSROOT}"
LIBS="$("${WX_CONFIG_REAL}" --libs | fix_paths)"

# wxWidgets configure detected -pthreads (Solaris cc), but cross-gcc
# 15 doesn't expand that into -lpthread. Solaris 7 thread support
# lives in libpthread.so.1 (provides _getfp@SUNW_0.9 + pthread_*),
# so add it explicitly.
LIBS="${LIBS} -lpthread"

# Modern GNU ld defaults to DT_RUNPATH (new dtags). Solaris 7 ld.so
# only honors DT_RPATH — DT_RUNPATH entries are silently ignored,
# which means our COMMON_LDFLAGS -R paths and the hello-side -R below
# would never be searched at runtime. Flip back to old dtags so
# DT_RPATH gets emitted.
LIBS="${LIBS} -Wl,--disable-new-dtags"

echo "+ ${CXX} ${CXXFLAGS} hello.cpp ${LIBS} -o hello"
# shellcheck disable=SC2086
${CXX} ${CXXFLAGS} hello.cpp ${LIBS} -o hello

# wxWidgets' COMMON_LDFLAGS embedded -R/opt/sysroot-build/usr/openwin/lib
# (a build-host path) into the binary's DT_RPATH. On the Solaris guest
# the runtime linker would search a non-existent dir before falling back
# to defaults. Replace with the runtime-correct paths.
# patchelf can underrun the virtual-address-space on this layout, so
# tolerate failure — the linker already wrote a /opt/sst/lib entry via
# COMMON_LDFLAGS' -R flag, which is what matters at runtime.
patchelf --force-rpath --set-rpath '/opt/sst/lib:/usr/openwin/lib' hello \
    && echo "patched DT_RPATH → /opt/sst/lib:/usr/openwin/lib" \
    || echo "patchelf failed (continuing — DT_RPATH from -Wl,--disable-new-dtags is in place)"

echo ""
file hello 2>/dev/null || head -c 20 hello | od -An -c
ls -lh hello

# Copy out to the host-mounted output dir so we can scp it onto the
# QEMU guest without a separate `docker cp` step.
mkdir -p /opt/output
cp hello /opt/output/hello
echo ""
echo "Wrote /opt/output/hello (host: cross-build-userland/output/hello)"
