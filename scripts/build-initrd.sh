#!/bin/bash
set -e

# =============================================================================
# Proxmox PXE Auto-Install - Build Script
# Creates custom initrd with embedded auto-install ISO
# =============================================================================

# =============================================================================
# Configuration (override via environment variables)
# =============================================================================
INPUT_DIR="${INPUT_DIR:-/input}"
OUTPUT_DIR="${OUTPUT_DIR:-/output}"
WORK_DIR="${WORK_DIR:-/work}"
TEMPLATES_DIR="${TEMPLATES_DIR:-/templates}"

# File paths
ANSWER_FILE="${ANSWER_FILE:-${INPUT_DIR}/answer.toml}"
ISO_PATTERN="${ISO_PATTERN:-*.iso}"

# Output filenames
OUTPUT_KERNEL="${OUTPUT_KERNEL:-vmlinuz}"
OUTPUT_INITRD="${OUTPUT_INITRD:-custom-initrd.img}"

# proxmox-auto-install-assistant options
FETCH_FROM="${FETCH_FROM:-iso}"

# Compression settings
ZSTD_LEVEL="${ZSTD_LEVEL:-19}"

# iPXE / Network boot settings
BOOT_SERVER_URL="${BOOT_SERVER_URL:-tftp://192.168.68.56}"
PVE_VERSION="${PVE_VERSION:-9.1-1}"
ASSETS_PATH="${ASSETS_PATH:-assets}"
MENUS_PATH="${MENUS_PATH:-menus}"

# =============================================================================

log() {
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] $*"
}

log "=== Starting Proxmox PXE Auto-Install Build ==="
log "Configuration:"
log "  INPUT_DIR:       $INPUT_DIR"
log "  OUTPUT_DIR:      $OUTPUT_DIR"
log "  WORK_DIR:        $WORK_DIR"
log "  TEMPLATES_DIR:   $TEMPLATES_DIR"
log "  ANSWER_FILE:     $ANSWER_FILE"
log "  ISO_PATTERN:     $ISO_PATTERN"
log "  OUTPUT_KERNEL:   $OUTPUT_KERNEL"
log "  OUTPUT_INITRD:   $OUTPUT_INITRD"
log "  FETCH_FROM:      $FETCH_FROM"
log "  ZSTD_LEVEL:      $ZSTD_LEVEL"
log "  BOOT_SERVER_URL: $BOOT_SERVER_URL"
log "  PVE_VERSION:     $PVE_VERSION"
log "  ASSETS_PATH:     $ASSETS_PATH"
log "  MENUS_PATH:      $MENUS_PATH"
log ""

# Create output subdirectories
mkdir -p "$OUTPUT_DIR/assets"
mkdir -p "$OUTPUT_DIR/menus"

# Check for required input files
ISO_FILE=$(find "$INPUT_DIR" -name "$ISO_PATTERN" -type f | head -1)

if [[ -z "$ISO_FILE" ]]; then
    log "ERROR: No ISO file found in $INPUT_DIR/ matching pattern '$ISO_PATTERN'"
    log "Please place a Proxmox VE ISO in the input directory"
    exit 1
fi

log "Found ISO: $ISO_FILE"

if [[ ! -f "$ANSWER_FILE" ]]; then
    log "ERROR: Answer file not found: $ANSWER_FILE"
    log "Please create an answer.toml file or set ANSWER_FILE env var"
    exit 1
fi

log "Found answer file: $ANSWER_FILE"

# =============================================================================
# Step 1: Create auto-install ISO with answer file
# =============================================================================
log "=== Step 1: Creating auto-install ISO ==="

cd "$WORK_DIR"

log "Using proxmox-auto-install-assistant to prepare ISO..."
proxmox-auto-install-assistant prepare-iso "$ISO_FILE" \
    --fetch-from "$FETCH_FROM" \
    --answer-file "$ANSWER_FILE" \
    --output "$WORK_DIR/proxmox-auto.iso"

AUTO_ISO="$WORK_DIR/proxmox-auto.iso"
log "Auto-install ISO created: $(du -h "$AUTO_ISO" | cut -f1)"

# =============================================================================
# Step 2: Extract auto-install ISO
# =============================================================================
log "=== Step 2: Extracting auto-install ISO ==="

mkdir -p iso_contents

log "Extracting ISO contents..."
7z x "$AUTO_ISO" -oiso_contents -y || {
    log "WARN: 7z returned warnings (likely symlink errors - this is normal)"
}

log "ISO extracted successfully"
ls -la iso_contents/

# =============================================================================
# Step 3: Copy kernel
# =============================================================================
log "=== Step 3: Copying kernel ==="

if [[ -f "iso_contents/boot/linux26" ]]; then
    cp iso_contents/boot/linux26 "$OUTPUT_DIR/assets/$OUTPUT_KERNEL"
    log "Copied kernel: boot/linux26 -> $OUTPUT_KERNEL"
elif [[ -f "iso_contents/boot/vmlinuz" ]]; then
    cp iso_contents/boot/vmlinuz "$OUTPUT_DIR/assets/$OUTPUT_KERNEL"
    log "Copied kernel: boot/vmlinuz -> $OUTPUT_KERNEL"
else
    log "ERROR: Could not find kernel in ISO"
    exit 1
fi

log "Kernel size: $(du -h "$OUTPUT_DIR/assets/$OUTPUT_KERNEL" | cut -f1)"

# =============================================================================
# Step 4: Extract initrd
# =============================================================================
log "=== Step 4: Extracting initrd ==="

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
# Step 5: Embed ISO in initrd
# =============================================================================
log "=== Step 5: Embedding ISO in initrd ==="

# Copy auto-install ISO into initrd as /proxmox.iso
log "Copying ISO into initrd (this may take a while)..."
cp "$AUTO_ISO" ./proxmox.iso

log "ISO copied. Size: $(du -h proxmox.iso | cut -f1)"

# =============================================================================
# Step 6: Repack initrd
# =============================================================================
log "=== Step 6: Repacking initrd ==="

log "Creating cpio archive..."
find . | cpio --quiet -o -H newc > ../custom-initrd.cpio

log "Compressing with zstd (level $ZSTD_LEVEL)..."
cd ..
zstd --progress "-$ZSTD_LEVEL" custom-initrd.cpio -o "$OUTPUT_DIR/assets/$OUTPUT_INITRD"

log "Custom initrd created: $(du -h "$OUTPUT_DIR/assets/$OUTPUT_INITRD" | cut -f1)"

# =============================================================================
# Step 7: Generate iPXE menu from template
# =============================================================================
log "=== Step 7: Generating iPXE menu ==="

IPXE_TEMPLATE="$TEMPLATES_DIR/proxmox.ipxe.template"
IPXE_OUTPUT="$OUTPUT_DIR/menus/proxmox.ipxe"

if [[ -f "$IPXE_TEMPLATE" ]]; then
    log "Generating iPXE menu from template..."
    sed -e "s|{{BOOT_SERVER_URL}}|$BOOT_SERVER_URL|g" \
        -e "s|{{PVE_VERSION}}|$PVE_VERSION|g" \
        -e "s|{{ASSETS_PATH}}|$ASSETS_PATH|g" \
        -e "s|{{MENUS_PATH}}|$MENUS_PATH|g" \
        -e "s|{{OUTPUT_KERNEL}}|$OUTPUT_KERNEL|g" \
        -e "s|{{OUTPUT_INITRD}}|$OUTPUT_INITRD|g" \
        "$IPXE_TEMPLATE" > "$IPXE_OUTPUT"
    log "iPXE menu generated: $IPXE_OUTPUT"
else
    log "WARN: iPXE template not found at $IPXE_TEMPLATE, skipping menu generation"
fi

# =============================================================================
# Step 8: Set permissions and cleanup
# =============================================================================
log "=== Step 8: Finalizing ==="

chmod -R 644 "$OUTPUT_DIR/assets"/* 2>/dev/null || true
chmod -R 644 "$OUTPUT_DIR/menus"/* 2>/dev/null || true

log "=== Build Complete ==="
log ""
log "Output files:"
log ""
log "Assets (copy to netboot server):"
ls -lh "$OUTPUT_DIR/assets/"
log ""
log "Menus (copy to netboot menus folder):"
ls -lh "$OUTPUT_DIR/menus/"
log ""
log "Next steps:"
log "1. Copy output/assets/* to your netboot.xyz assets folder"
log "2. Copy output/menus/* to your netboot.xyz menus folder"
log "3. Boot target machine with 8GB+ RAM via PXE"
