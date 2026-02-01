#!/bin/bash
set -e

# =============================================================================
# Proxmox PXE Auto-Install - Build Script
# Creates custom initrd with embedded auto-install ISO
# =============================================================================

log() {
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] $*"
}

log "=== Starting Proxmox PXE Auto-Install Build ==="

# Check for required input files
ISO_FILE=$(find /input -name "*.iso" -type f | head -1)
ANSWER_FILE="/input/answer.toml"

if [[ -z "$ISO_FILE" ]]; then
    log "ERROR: No ISO file found in /input/"
    log "Please place a Proxmox VE ISO in the input directory"
    exit 1
fi

log "Found ISO: $ISO_FILE"

if [[ ! -f "$ANSWER_FILE" ]]; then
    log "ERROR: No answer.toml found in /input/"
    log "Please create an answer.toml file"
    exit 1
fi

log "Found answer file: $ANSWER_FILE"

# =============================================================================
# Step 1: Extract ISO
# =============================================================================
log "=== Step 1: Extracting ISO ==="

cd /work
mkdir -p iso_contents

log "Extracting ISO contents..."
7z x "$ISO_FILE" -oiso_contents -y || {
    log "WARN: 7z returned warnings (likely symlink errors - this is normal)"
}

log "ISO extracted successfully"
ls -la iso_contents/

# =============================================================================
# Step 2: Copy kernel
# =============================================================================
log "=== Step 2: Copying kernel ==="

if [[ -f "iso_contents/boot/linux26" ]]; then
    cp iso_contents/boot/linux26 /output/vmlinuz
    log "Copied kernel: boot/linux26 -> vmlinuz"
elif [[ -f "iso_contents/boot/vmlinuz" ]]; then
    cp iso_contents/boot/vmlinuz /output/vmlinuz
    log "Copied kernel: boot/vmlinuz -> vmlinuz"
else
    log "ERROR: Could not find kernel in ISO"
    exit 1
fi

log "Kernel size: $(du -h /output/vmlinuz | cut -f1)"

# =============================================================================
# Step 3: Extract initrd
# =============================================================================
log "=== Step 3: Extracting initrd ==="

INITRD_FILE=""
if [[ -f "iso_contents/boot/initrd.img" ]]; then
    INITRD_FILE="iso_contents/boot/initrd.img"
elif [[ -f "iso_contents/boot/initrd" ]]; then
    INITRD_FILE="iso_contents/boot/initrd"
fi

if [[ -z "$INITRD_FILE" ]]; then
    log "ERROR: Could not find initrd in ISO"
    exit 1
fi

log "Found initrd: $INITRD_FILE"
log "Initrd size: $(du -h $INITRD_FILE | cut -f1)"

# Detect compression type
INITRD_TYPE=$(file "$INITRD_FILE")
log "Initrd type: $INITRD_TYPE"

mkdir -p initrd_work
cd initrd_work

if echo "$INITRD_TYPE" | grep -q "Zstandard"; then
    log "Decompressing zstd initrd..."
    zstd -d "../$INITRD_FILE" -o initrd.cpio
elif echo "$INITRD_TYPE" | grep -q "XZ"; then
    log "Decompressing xz initrd..."
    xz -d -c "../$INITRD_FILE" > initrd.cpio
elif echo "$INITRD_TYPE" | grep -q "gzip"; then
    log "Decompressing gzip initrd..."
    gunzip -c "../$INITRD_FILE" > initrd.cpio
else
    log "Assuming uncompressed or trying zstd..."
    zstd -d "../$INITRD_FILE" -o initrd.cpio 2>/dev/null || cp "../$INITRD_FILE" initrd.cpio
fi

mkdir -p extracted
cd extracted

log "Extracting cpio archive..."
cpio -idv < ../initrd.cpio 2>/dev/null || cpio -id < ../initrd.cpio

log "Initrd extracted. Contents:"
ls -la

# =============================================================================
# Step 4: Create auto-install ISO with answer file
# =============================================================================
log "=== Step 4: Creating auto-install ISO ==="

cd /work

# Check if proxmox-auto-install-assistant is available
if command -v proxmox-auto-install-assistant &> /dev/null; then
    log "Using proxmox-auto-install-assistant to prepare ISO..."
    proxmox-auto-install-assistant prepare-iso "$ISO_FILE" \
        --fetch-from iso \
        --answer-file "$ANSWER_FILE" \
        --output /work/proxmox-auto.iso
    AUTO_ISO="/work/proxmox-auto.iso"
else
    log "proxmox-auto-install-assistant not available"
    log "Using original ISO with answer file embedded manually..."

    # Copy answer file into initrd
    cp "$ANSWER_FILE" /work/initrd_work/extracted/answer.toml
    AUTO_ISO="$ISO_FILE"
fi

# =============================================================================
# Step 5: Embed ISO in initrd
# =============================================================================
log "=== Step 5: Embedding ISO in initrd ==="

cd /work/initrd_work/extracted

# Copy ISO into initrd as /proxmox.iso
log "Copying ISO into initrd (this may take a while)..."
cp "$AUTO_ISO" ./proxmox.iso

log "ISO copied. Size: $(du -h proxmox.iso | cut -f1)"

# =============================================================================
# Step 6: Repack initrd
# =============================================================================
log "=== Step 6: Repacking initrd ==="

log "Creating cpio archive..."
find . | cpio --quiet -o -H newc > ../custom-initrd.cpio

log "Compressing with zstd..."
cd ..
zstd -19 custom-initrd.cpio -o /output/custom-initrd.img

log "Custom initrd created: $(du -h /output/custom-initrd.img | cut -f1)"

# =============================================================================
# Step 7: Set permissions and cleanup
# =============================================================================
log "=== Step 7: Finalizing ==="

chmod 644 /output/*

log "=== Build Complete ==="
log ""
log "Output files:"
ls -lh /output/
log ""
log "Next steps:"
log "1. Copy output files to your netboot.xyz assets folder"
log "2. Update your iPXE menu to point to these files"
log "3. Boot target machine with 8GB+ RAM via PXE"
