# Compiler only. Game sources, saves and the ROM never enter image layers.
FROM ubuntu:24.04
RUN apt-get update -qq && DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
      clang cmake ninja-build libc6-dev make \
 && rm -rf /var/lib/apt/lists/*
COPY SDL3-3.4.18.tar.gz /tmp/
RUN cd /tmp \
 && echo '9c75cf16330322c217dedd2e0609f1124f1b54b8633e763467b4684d0f4334a3  SDL3-3.4.18.tar.gz' | sha256sum -c - \
 && tar xzf SDL3-3.4.18.tar.gz \
 && CC=clang cmake -G Ninja -S SDL3-3.4.18 -B sdl -DCMAKE_BUILD_TYPE=Release \
    -DSDL_UNIX_CONSOLE_BUILD=ON -DSDL_SHARED=ON -DSDL_STATIC=OFF \
    -DSDL_TESTS=OFF -DSDL_TEST_LIBRARY=OFF \
 && cmake --build sdl --parallel 4 && cmake --install sdl \
 && rm -rf SDL3-3.4.18* sdl
USER ubuntu
WORKDIR /build
