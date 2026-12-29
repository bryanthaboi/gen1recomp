# HeartGold test guest: LÖVE and melonDS on a virtual display, for OrbStack.
# Holds only public software. The ROM, saves and captures are never copied in.
FROM ubuntu:24.04@sha256:541f4bc68ba6724c7bbf055e3f8e9fd1be134f690a5521a22e7904249ed82f09

# The base image drops man pages, and the love package will not install
# without its own.
RUN mkdir -p /usr/share/man/man6 \
 && echo 'path-include=/usr/share/man/man6/love*' >/etc/dpkg/dpkg.cfg.d/love-man \
 && apt-get update -qq \
 && DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
      ca-certificates unzip procps \
      xvfb xauth openbox xdotool x11-utils imagemagick fonts-dejavu-core \
      libgl1-mesa-dri libglx-mesa0 libgl1 libegl1 libopengl0 mesa-utils \
      love luajit python3 python3-pil python3-numpy \
      libqt6core6t64 libqt6gui6t64 libqt6widgets6t64 libqt6network6t64 \
      libqt6multimedia6 libqt6opengl6t64 libqt6openglwidgets6t64 libqt6svg6 \
      libsdl2-2.0-0 libpcap0.8t64 libarchive13t64 libenet7 libslirp0 libfaad2 libzstd1 \
 && rm -rf /var/lib/apt/lists/*

# Official release build, https://github.com/melonDS-emu/melonDS/releases/tag/1.1
ADD --checksum=sha256:43bd28d9e6e864f08747905c9cbdeac701880d75f2dedad737279c7a005790f4 \
    https://github.com/melonDS-emu/melonDS/releases/download/1.1/melonDS-1.1-ubuntu-aarch64.zip /opt/melonds.zip
RUN unzip -q /opt/melonds.zip -d /opt/melonds \
 && install -m 755 "$(find /opt/melonds -type f -name melonDS)" /usr/local/bin/melonDS \
 && ldd /usr/local/bin/melonDS && ! ldd /usr/local/bin/melonDS | grep "not found"

COPY hg-entry hg-shot hg-driver hg-melonds hg-check /usr/local/bin/
RUN mkdir /project /rom /out \
 && { love --version; luajit -v; echo "melonDS 1.1 $(sha256sum /usr/local/bin/melonDS | cut -d' ' -f1)"; } >/etc/hg-versions

ENV DISPLAY=:99 HOME=/home/ubuntu HEARTGOLD_ROM=/rom/heartgold.nds \
    LIBGL_ALWAYS_SOFTWARE=1 QT_QPA_PLATFORM=xcb \
    SDL_AUDIODRIVER=dummy ALSOFT_DRIVERS=null LC_ALL=C.UTF-8
USER ubuntu
WORKDIR /project
ENTRYPOINT ["hg-entry"]
