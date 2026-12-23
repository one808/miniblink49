#!/usr/bin/env bash
# Build the FFmpeg DLL that miniblink delay-loads for HTML5 media.
#
# miniblink links against 3rdlib/ffmpeg.dll.lib (x86) and
# 3rdlib/ffmpeg_x64.dll.lib (x64), and both are generated from an FFmpeg 2.8.git
# build. The vendored tree in third_party/ffmpeg carries the matching headers
# (libavcodec 57.22.100 / libavformat 57.21.100 / libavutil 55.13.100), so
# building that same tree keeps struct layouts ABI-compatible.
#
# FFmpeg's own shared build produces one DLL per library. miniblink wants a
# single DLL, so this script links the static libraries into one image and pins
# the export surface to the whitelist in ffmpeg.def.
#
# Usage: ./build-ffmpeg.sh <x64|x86> <output-dir>

set -euo pipefail

ARCH="${1:?usage: build-ffmpeg.sh <x64|x86> <output-dir>}"
OUT="${2:?usage: build-ffmpeg.sh <x64|x86> <output-dir>}"

case "$ARCH" in
    x64) FF_ARCH=x86_64; TRIPLE=x86_64-w64-mingw32; DLL_NAME=ffmpeg_x64.dll ;;
    x86) FF_ARCH=x86;    TRIPLE=i686-w64-mingw32;   DLL_NAME=ffmpeg.dll     ;;
    *) echo "unknown arch: $ARCH" >&2; exit 1 ;;
esac

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SRC="$ROOT/third_party/ffmpeg"
DEF="$ROOT/ffmpeg/ffmpeg.def"
BUILD="$ROOT/ffmpeg/build-$ARCH"

rm -rf "$BUILD"
mkdir -p "$BUILD" "$OUT"

echo "== configuring ffmpeg for $FF_ARCH ($TRIPLE) =="
cd "$SRC"
make distclean >/dev/null 2>&1 || true
./configure \
    --cross-prefix="${TRIPLE}-" \
    --target-os=mingw32 \
    --arch="$FF_ARCH" \
    --disable-shared --enable-static \
    --disable-programs --disable-doc --disable-debug \
    --disable-avdevice --disable-avfilter --disable-postproc --disable-avresample \
    --disable-everything \
    --enable-decoder=h264,aac,aac_latm,mp3,mp2,vorbis,opus,vp8,vp9,flac,pcm_s16le,pcm_s16be,pcm_u8,pcm_f32le,pcm_s24le \
    --enable-demuxer=mov,matroska,flv,mp3,wav,ogg,avi,mpegts,aac,flac,m4v \
    --enable-parser=h264,aac,mpegaudio,vorbis,opus,vp8,vp9 \
    --enable-bsf=h264_mp4toannexb,aac_adtstoasc \
    --enable-protocol=file,pipe \
    --disable-doc \
    > "$BUILD/configure.log" 2>&1

echo "== building (this takes a few minutes) =="
make -j"$(nproc)" > "$BUILD/make.log" 2>&1

echo "== linking single DLL =="
LIBS=(
    "$SRC/libavformat/libavformat.a"
    "$SRC/libavcodec/libavcodec.a"
    "$SRC/libswresample/libswresample.a"
    "$SRC/libswscale/libswscale.a"
    "$SRC/libavutil/libavutil.a"
)

"${TRIPLE}-gcc" -shared -o "$OUT/$DLL_NAME" \
    -Wl,--whole-archive "${LIBS[@]}" -Wl,--no-whole-archive \
    -Wl,--out-implib,"$OUT/${DLL_NAME%.dll}.dll.lib" \
    -Wl,--def,"$DEF" \
    -Wl,--kill-at=0 \
    -static -static-libgcc \
    -lws2_32 -lsecur32 -lbcrypt -luser32 -lkernel32 -lole32

echo "== verifying exports =="
SYMS="$BUILD/exports.txt"
"${TRIPLE}-objdump" -p "$OUT/$DLL_NAME" | awk '/Export Address Table/,0' > "$SYMS"

MISSING=0
while read -r name; do
    case "$name" in ''|'LIBRARY'*|'EXPORTS'*|';'*|' '*|'#'*) continue ;; esac
    if ! grep -qE "[[:space:]]${name}\$" "$SYMS"; then
        echo "  MISSING: $name"
        MISSING=$((MISSING + 1))
    fi
done < "$DEF"

if [ "$MISSING" -ne 0 ]; then
    echo "== $MISSING required symbol(s) missing from $DLL_NAME ==" >&2
    exit 1
fi

ls -l "$OUT/$DLL_NAME"
echo "== done: $OUT/$DLL_NAME =="
