# Linux test environment for Gallop. Contains everything EXCEPT OpenEdge (proprietary, licensed): mount your own
# Linux OpenEdge 12.8 install at /usr/dlc (see tests/docker/run.sh). Debian trixie ships openssl 3.5, which the TLS
# fixture generator needs (3.4+).
FROM debian:trixie-slim
RUN apt-get update && apt-get install -y --no-install-recommends \
        python3 openssl ca-certificates bash procps file \
        libncurses6 libstdc++6 zlib1g locales \
    && rm -rf /var/lib/apt/lists/* \
    && sed -i 's/# en_US.UTF-8/en_US.UTF-8/' /etc/locale.gen && locale-gen
ENV LANG=en_US.UTF-8 DLC=/usr/dlc PATH=/usr/dlc/bin:$PATH TERM=xterm
WORKDIR /work
# the repo is mounted read-only at /repo; tests run from a writable copy so ablunit/ and tests/tls/out stay in the container
CMD ["bash", "-c", "rm -rf /work/* && tar -C /repo --exclude=.git --exclude=.builder --exclude=ablunit --exclude=dist --exclude=tests/tls/out -cf - . | tar -C /work -xf - && cd /work && build/test.sh \"$@\"", "--"]
