#!/bin/bash
# FFmpeg development version for HyperMPV, installed over MSYS2's FFmpeg in the
# dependency folder. Feature list: MSYS2's mingw-w64-ffmpeg recipe.
# Source: .private/toolchains/ffmpeg-dev/src (commit in COMMIT, VERSION written by hand).
# FFmpeg cannot build below a path with spaces and stores its configure line in the
# DLLs, so everything goes through the neutral junction C:\hm-build -> .private\toolchains.
set -euo pipefail
R=/c/hm-build; W=C:/hm-build
test -f $R/ffmpeg-dev/src/configure
export PATH="$R/llvm-mingw-20261020-ucrt-x86_64/bin:$R/mpv-gpu-deps/sysroot/ucrt64/bin:$R/msys/usr/bin:/usr/bin:/bin"
export PKG_CONFIG_LIBDIR="$W/mpv-gpu-deps/sysroot/ucrt64/lib/pkgconfig;$W/mpv-gpu-deps/sysroot/ucrt64/share/pkgconfig"
export TMPDIR=$R/ffmpeg-dev/tmp; mkdir -p $TMPDIR $R/ffmpeg-dev/build; cd $R/ffmpeg-dev/build
if [ ! -f ffbuild/config.mak ]; then
  ../src/configure --prefix=$W/ffmpeg-dev/install --target-os=mingw32 --arch=x86_64 \
    --cc=clang --cxx=clang++ --ar=llvm-ar --ranlib=llvm-ranlib --nm=llvm-nm --strip=llvm-strip --windres=llvm-windres --pkg-config=pkgconf \
    --extra-cflags="-isystem $W/mpv-gpu-deps/sysroot/ucrt64/include" --extra-ldflags="-L$W/mpv-gpu-deps/sysroot/ucrt64/lib" \
    --enable-shared --disable-static --disable-debug --disable-doc --disable-programs --enable-pic --enable-runtime-cpudetect \
    --enable-gpl --enable-version3 --enable-d3d11va --enable-d3d12va --enable-dxva2 --enable-vulkan --enable-amf --enable-nvenc \
    --enable-ffnvcodec --enable-cuvid --enable-nvdec --enable-frei0r --enable-gmp --enable-gnutls --enable-iconv --enable-libaom --enable-libass \
    --enable-libbluray --enable-libcaca --enable-libdav1d --enable-libfontconfig --enable-libfreetype --enable-libfribidi --enable-libgme \
    --enable-libgsm --enable-libharfbuzz --enable-libjxl --enable-liblc3 --enable-libmodplug --enable-libmp3lame --enable-libopencore_amrnb \
    --enable-libopencore_amrwb --enable-libopenjpeg --enable-libopus --enable-libplacebo --enable-librav1e --enable-librsvg --enable-librtmp \
    --enable-libsoxr --enable-libspeex --enable-libsrt --enable-libssh --enable-libsvtav1 --enable-libtheora --enable-libvidstab \
    --enable-libvorbis --enable-libvpl --enable-libvpx --enable-libwebp --enable-libx264 --enable-libx265 --enable-libxml2 --enable-libxvid \
    --enable-libzimg --enable-libzvbi --enable-openal --enable-swresample --enable-whisper --enable-zlib
fi
make -j"${JOBS:-12}"
make install
# Over the packaged FFmpeg in the dependency folder, with a prefix like all other .pc files.
X=$R/mpv-gpu-deps/sysroot/ucrt64
sed -i 's#^prefix=.*#prefix=/ucrt64#; s#C:/hm-build/ffmpeg-dev/install#${prefix}#g' ../install/lib/pkgconfig/*.pc
cp -r ../install/bin/. $X/bin/; cp -r ../install/include/. $X/include/; cp -r ../install/lib/. $X/lib/
