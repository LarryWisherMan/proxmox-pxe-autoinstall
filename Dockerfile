FROM debian:bookworm

ARG DEBIAN_FRONTEND="noninteractive"

# Install base packages and add Proxmox repository
RUN apt-get update && apt-get install -y \
    cpio \
    curl \
    file \
    gnupg \
    initramfs-tools-core \
    p7zip-full \
    rsync \
    wget \
    xorriso \
    xz-utils \
    zstd \
    && rm -rf /var/lib/apt/lists/*

# Add Proxmox VE repository and install proxmox-auto-install-assistant
RUN wget https://enterprise.proxmox.com/debian/proxmox-release-bookworm.gpg -O /etc/apt/trusted.gpg.d/proxmox-release-bookworm.gpg \
    && echo "deb http://download.proxmox.com/debian/pve bookworm pve-no-subscription" > /etc/apt/sources.list.d/pve.list \
    && apt-get update \
    && apt-get install -y proxmox-auto-install-assistant \
    && rm -rf /var/lib/apt/lists/* /tmp/* /var/tmp/*

RUN mkdir -p /input /output /work

COPY scripts/build-initrd.sh /build-initrd.sh
RUN chmod +x /build-initrd.sh

ENTRYPOINT ["/build-initrd.sh"]
