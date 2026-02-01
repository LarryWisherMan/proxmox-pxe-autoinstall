FROM ubuntu:noble

ARG DEBIAN_FRONTEND="noninteractive"

RUN apt-get update && apt-get install -y \
    cpio \
    curl \
    file \
    initramfs-tools-core \
    p7zip-full \
    rsync \
    xz-utils \
    zstd \
    && rm -rf /var/lib/apt/lists/* /tmp/* /var/tmp/*

RUN mkdir -p /input /output /work

COPY scripts/build-initrd.sh /build-initrd.sh
RUN chmod +x /build-initrd.sh

ENTRYPOINT ["/build-initrd.sh"]
