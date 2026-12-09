PKG_CODE="SSTwxwd"
VERSION="3.0.5"
URL="https://github.com/wxWidgets/wxWidgets/releases/download/v${VERSION}/wxWidgets-${VERSION}.tar.bz2"
SHA256="8aacd56b462f42fb6e33b4d8f5d40be5abc3d3b41348ea968aa515cc8285d813"

build_wxwidgets() {
    banner "Building: wxWidgets ${VERSION}"
    local staging_destination="${STAGING}/wxwidgets"
    local source_directory="${WORK}/wxWidgets-${VERSION}"
    rm -rf "$staging_destination" "${source_directory}"

    ensure_deps wxwidgets

    download "${URL}" "${SOURCES}/wxWidgets-${VERSION}.tar.bz2"
    verify_sha256 "${SOURCES}/wxWidgets-${VERSION}.tar.bz2" "${SHA256}"
    cd "$WORK" && tar xf "${SOURCES}/wxWidgets-${VERSION}.tar.bz2"

    # wxWidgets build runs out-of-tree. Dedicated build dir lives under
    # ${source_directory}/build-x11 per upstream convention.
    local build_dir="${source_directory}/build-x11"
    mkdir -p "${build_dir}"
    cd "${build_dir}"

    # Cross-compile config cache. wxWidgets' configure runs a few
    # AC_TRY_RUN probes which can't execute on a SPARC binary from a
    # Linux build host. Pre-answer the ones that matter for Solaris 7.
    cat > config.cache <<'CACHE'
wx_cv_func_putenv_void=no
wx_cv_sizeof_wchar_t=4
wx_cv_var_timezone=timezone
ac_cv_func_setpgrp_void=yes
ac_cv_sys_file_offset_bits=no
# SPARC Solaris uses big-endian byte order.
ac_cv_c_bigendian=yes
# Solaris 7 lacks these libc entry points. Use wxWidgets' wide-string fallbacks.
ac_cv_func_wcscasecmp=no
ac_cv_func_wcsncasecmp=no
CACHE

    # Solaris 7 X11 lives under /usr/openwin (not /usr/include/X11).
    # AC_PATH_X doesn't probe /usr/openwin, so hint configure explicitly.
    local x11_include="${SYSROOT}/usr/openwin/include"
    local x11_lib="${SYSROOT}/usr/openwin/lib"

    log "  Configuring wxWidgets (X11/wxUniversal backend)..."
    "${source_directory}/configure" \
        --host="${TARGET}" \
        --build="${BUILD}" \
        --prefix="${PREFIX}" \
        --cache-file=config.cache \
        --x-includes="${x11_include}" \
        --x-libraries="${x11_lib}" \
        --with-x11 \
        --enable-universal \
        --enable-monolithic \
        --enable-unicode \
        --disable-shared \
        --with-libpng=sys \
        --with-libjpeg=sys \
        --with-zlib=sys \
        --without-libtiff \
        --without-libxpm \
        --without-libnotify \
        --without-libsdl \
        --without-opengl \
        --without-expat \
        --without-regex \
        --disable-mediactrl \
        --disable-webview \
        --disable-sound \
        --disable-gif \
        --disable-pcx \
        --disable-iff \
        --disable-pnm \
        --disable-tga \
        --disable-tooltips \
        --disable-richtooltip \
        --disable-richtext \
        --disable-fs_inet \
        --disable-fs_zip \
        --disable-debug \
        --without-subdirs \
        CC="${CC}" \
        CXX="${CXX}" \
        AR="${AR}" \
        LD="${LD}" \
        RANLIB="${RANLIB}" \
        STRIP="${STRIP}" \
        NM="${NM}" \
        CPPFLAGS="${COMMON_CPPFLAGS} -I${x11_include}" \
        CFLAGS="${COMMON_CFLAGS}" \
        CXXFLAGS="${COMMON_CXXFLAGS:-${COMMON_CFLAGS}}" \
        LDFLAGS="${COMMON_LDFLAGS} -L${x11_lib}" \
        LIBS="${COMMON_LIBS}" \
        > "${LOGS}/wxwidgets-configure.log" 2>&1 \
    || { log "  wxWidgets configure FAILED:"; tail -80 "${LOGS}/wxwidgets-configure.log"; return 1; }

    log "  Building wxWidgets..."
    logged_make "${LOGS}/wxwidgets-make.log" -j"${NPROC}" || {
        log "  wxWidgets make FAILED — see ${LOGS}/wxwidgets-make.log"
        return 1
    }

    log "  Installing wxWidgets to staging..."
    logged_make "${LOGS}/wxwidgets-install.log" install DESTDIR="${staging_destination}" || {
        log "  wxWidgets install FAILED"
        return 1
    }

    # Stage libs/headers/wx-config into the sysroot so downstream
    # packages (a future MUSHclient port, etc.) find them.
    cp -a "${staging_destination}${PREFIX}/lib"/libwx*.a "${SYSROOT}${PREFIX}/lib/" 2>/dev/null || true
    cp -a "${staging_destination}${PREFIX}/lib"/libwx*.so* "${SYSROOT}${PREFIX}/lib/" 2>/dev/null || true
    cp -a "${staging_destination}${PREFIX}/lib"/wx "${SYSROOT}${PREFIX}/lib/" 2>/dev/null || true
    cp -a "${staging_destination}${PREFIX}/include"/wx-* "${SYSROOT}${PREFIX}/include/" 2>/dev/null || true
    cp -a "${staging_destination}${PREFIX}/bin"/wx-config "${SYSROOT}${PREFIX}/bin/" 2>/dev/null || true

    pkg_staging "${PKG_CODE}" "${VERSION}" "${staging_destination}" "${PACKAGES_DIR}/wxwidgets"
}
