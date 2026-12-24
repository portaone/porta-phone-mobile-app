# ── Stage 1: build pjsua with video support ──────────────────────────────────
FROM debian:trixie-slim AS pjsip-builder

ENV DEBIAN_FRONTEND=noninteractive

RUN apt-get update && apt-get install -y --no-install-recommends \
    build-essential \
    ca-certificates \
    git \
    pkg-config \
    libssl-dev \
    libopus-dev \
    libavcodec-dev \
    libavformat-dev \
    libavutil-dev \
    libswscale-dev \
    libvpx-dev \
    libasound2-dev \
    libsdl2-dev \
    && rm -rf /var/lib/apt/lists/*

WORKDIR /build
# A released version, not the tip of master: VP8 through FFmpeg was broken in 2.16 and 2.17
# (wrong RTP payload descriptor), fixed in 2.18.
ARG PJPROJECT_REF=2.18
RUN git clone --depth 1 --branch ${PJPROJECT_REF} https://github.com/pjsip/pjproject.git

WORKDIR /build/pjproject
# config_site.h is PJSIP's official override file; force-enable video + SDL device.
# VP9 through libvpx is off unless asked for; the line changes nothing in an FFmpeg build.
RUN printf '#define PJMEDIA_HAS_VIDEO 1\n#define PJMEDIA_VIDEO_DEV_HAS_SDL 1\n#define PJMEDIA_HAS_VPX_CODEC_VP9 1\n' \
    > pjlib/include/pj/config_site.h

# What encodes and decodes VP8 and VP9:
#   libvpx - PJSIP's own codec. The default: it kept working in 2.16 and 2.17, where the
#            FFmpeg one sent a wrong RTP payload descriptor that browsers cannot decode.
#   ffmpeg - the codecs of FFmpeg, as this image was built before the choice existed.
# H.264 and H.263 come from FFmpeg either way. With libvpx found, configure switches the
# FFmpeg VP8/VP9 codecs off by itself, so the choice is one flag.
ARG VP8_CODEC=libvpx
RUN case "$VP8_CODEC" in \
      libvpx) VPX_FLAG= ;; \
      ffmpeg) VPX_FLAG=--disable-vpx ;; \
      *) echo "VP8_CODEC must be libvpx or ffmpeg, got '$VP8_CODEC'" >&2; exit 1 ;; \
    esac && \
    ./configure $VPX_FLAG && make dep && make && make install && \
    cp pjsip-apps/bin/pjsua-* /usr/local/bin/pjsua

# -- Stage 2: the video files pjsua sends -------------------------------------
# pjsua reads only uncompressed AVI, far too large to keep in the repository, so the files
# are made here: the clip of bin/media/vid.mp4, and a test pattern with a frame counter and
# a clock, on which a frozen or skipped frame shows. 720x480 at 15 fps is what the video
# codecs of pjsua send by default, so nothing is scaled again.
FROM debian:trixie-slim AS media

ENV DEBIAN_FRONTEND=noninteractive

RUN apt-get update && apt-get install -y --no-install-recommends ffmpeg \
    && rm -rf /var/lib/apt/lists/*

COPY bin/media/vid.mp4 /media/vid.mp4
RUN ffmpeg -v error -i /media/vid.mp4 -an \
      -vf "fps=15,scale=-2:480,pad=720:480:(ow-iw)/2:0:black" \
      -c:v rawvideo -pix_fmt yuv420p -vtag I420 /media/vid.avi && \
    ffmpeg -v error -f lavfi -i testsrc2=size=720x480:rate=15 -t 10 \
      -c:v rawvideo -pix_fmt yuv420p -vtag I420 /media/pattern.avi

# -- Stage 3: runtime image with Dart SDK -------------------------------------
FROM dart:stable

ENV DEBIAN_FRONTEND=noninteractive

RUN apt-get update && apt-get install -y --no-install-recommends \
    libssl3 \
    libopus0 \
    libavcodec61 \
    libavformat61 \
    libavutil59 \
    libswscale8 \
    libvpx9 \
    libasound2t64 \
    libsdl2-2.0-0 \
    && rm -rf /var/lib/apt/lists/*

COPY --from=pjsip-builder /usr/local/bin/pjsua /usr/local/bin/pjsua

# SDL_VIDEODRIVER=offscreen lets SDL (and pjsua video) run without a display
ENV SDL_VIDEODRIVER=offscreen

WORKDIR /app

# resolution: workspace is only valid inside a Melos workspace — strip it here
COPY pubspec.yaml ./
RUN sed -i '/^resolution:/d' pubspec.yaml && dart pub get

COPY bin/ bin/
COPY --from=media /media/vid.avi /media/pattern.avi bin/media/

EXPOSE 7788
CMD ["dart", "run", "bin/server.dart"]
