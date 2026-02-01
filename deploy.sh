#!/bin/bash
set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# =============================================================================
# Load environment file
# =============================================================================
ENV_FILE=""
if [[ -f "$SCRIPT_DIR/.env" ]]; then
    ENV_FILE="$SCRIPT_DIR/.env"
elif [[ -f "$SCRIPT_DIR/default.env" ]]; then
    ENV_FILE="$SCRIPT_DIR/default.env"
fi

if [[ -n "$ENV_FILE" ]]; then
    set -a
    source <(grep -v '^\s*#' "$ENV_FILE" | grep -v '^\s*$')
    set +a
fi

# =============================================================================
# Configuration (from env or defaults)
# =============================================================================
OUTPUT_KERNEL="${OUTPUT_KERNEL:-vmlinuz}"
OUTPUT_INITRD="${OUTPUT_INITRD:-custom-initrd.img}"

# Remote paths (can be overridden via command line)
REMOTE_ASSETS_PATH="${REMOTE_ASSETS_PATH:-/opt/netboot/assets}"
REMOTE_MENUS_PATH="${REMOTE_MENUS_PATH:-}"

SSH_TARGET=""

# =============================================================================
# Usage
# =============================================================================
usage() {
    echo "Usage: $0 <user@host> [options]"
    echo ""
    echo "Deploy Proxmox PXE files to netboot.xyz server"
    echo ""
    echo "Arguments:"
    echo "  user@host              SSH target (e.g., root@192.168.68.56)"
    echo ""
    echo "Options:"
    echo "  -a, --assets PATH      Remote assets directory (default: $REMOTE_ASSETS_PATH)"
    echo "  -m, --menus PATH       Remote menus directory (default: auto-detect)"
    echo "  -h, --help             Show this help"
    echo ""
    echo "Environment variables (via .env):"
    echo "  OUTPUT_KERNEL          Kernel filename (current: $OUTPUT_KERNEL)"
    echo "  OUTPUT_INITRD          Initrd filename (current: $OUTPUT_INITRD)"
    echo "  REMOTE_ASSETS_PATH     Default remote assets path"
    echo "  REMOTE_MENUS_PATH      Default remote menus path"
    echo ""
    echo "Example:"
    echo "  $0 root@192.168.68.56"
    echo "  $0 root@192.168.68.56 -a /srv/tftp/assets -m /srv/tftp/menus"
    exit 1
}

# =============================================================================
# Parse arguments
# =============================================================================
while [[ $# -gt 0 ]]; do
    case $1 in
        -a|--assets)
            REMOTE_ASSETS_PATH="$2"
            shift 2
            ;;
        -m|--menus)
            REMOTE_MENUS_PATH="$2"
            shift 2
            ;;
        -h|--help)
            usage
            ;;
        *)
            if [[ -z "$SSH_TARGET" ]]; then
                SSH_TARGET="$1"
            else
                echo "Unknown option: $1"
                usage
            fi
            shift
            ;;
    esac
done

if [[ -z "$SSH_TARGET" ]]; then
    echo "ERROR: SSH target required"
    usage
fi

# =============================================================================
# Check output files exist
# =============================================================================
KERNEL_FILE="$SCRIPT_DIR/output/assets/$OUTPUT_KERNEL"
INITRD_FILE="$SCRIPT_DIR/output/assets/$OUTPUT_INITRD"
IPXE_FILE="$SCRIPT_DIR/output/menus/proxmox.ipxe"

if [[ ! -f "$KERNEL_FILE" ]]; then
    echo "ERROR: Kernel not found: $KERNEL_FILE"
    echo "Run build.sh first."
    exit 1
fi

if [[ ! -f "$INITRD_FILE" ]]; then
    echo "ERROR: Initrd not found: $INITRD_FILE"
    echo "Run build.sh first."
    exit 1
fi

# =============================================================================
# Deploy
# =============================================================================
echo "=== Deploying Proxmox PXE Files ==="
echo "Target: $SSH_TARGET"
echo "Remote assets path: $REMOTE_ASSETS_PATH"
echo "Kernel: $OUTPUT_KERNEL"
echo "Initrd: $OUTPUT_INITRD"
echo ""

# Create remote directories
echo "Creating remote directories..."
ssh "$SSH_TARGET" "mkdir -p $REMOTE_ASSETS_PATH"

# Copy assets
echo "Copying $OUTPUT_KERNEL..."
scp "$KERNEL_FILE" "$SSH_TARGET:$REMOTE_ASSETS_PATH/"

echo "Copying $OUTPUT_INITRD (this may take a while)..."
scp "$INITRD_FILE" "$SSH_TARGET:$REMOTE_ASSETS_PATH/"

# Copy iPXE menu if it exists
if [[ -f "$IPXE_FILE" ]]; then
    echo ""
    echo "Copying iPXE menu..."

    if [[ -n "$REMOTE_MENUS_PATH" ]]; then
        ssh "$SSH_TARGET" "mkdir -p $REMOTE_MENUS_PATH"
        scp "$IPXE_FILE" "$SSH_TARGET:$REMOTE_MENUS_PATH/"
        echo "iPXE menu copied to: $REMOTE_MENUS_PATH"
    else
        # Try to auto-detect menus path (common netboot.xyz locations)
        DETECTED_PATH=$(ssh "$SSH_TARGET" "ls -d /var/lib/docker/volumes/*netboot*/_data/menus 2>/dev/null | head -1" || echo "")
        if [[ -n "$DETECTED_PATH" ]]; then
            scp "$IPXE_FILE" "$SSH_TARGET:$DETECTED_PATH/"
            echo "iPXE menu copied to: $DETECTED_PATH"
        else
            echo "WARN: Could not auto-detect menus path"
            echo "Please manually copy output/menus/proxmox.ipxe or use -m option"
        fi
    fi
else
    echo ""
    echo "WARN: iPXE menu not found at $IPXE_FILE"
fi

# =============================================================================
# Summary
# =============================================================================
echo ""
echo "=== Deployment Complete ==="
echo ""
echo "Files deployed to $SSH_TARGET:"
ssh "$SSH_TARGET" "ls -lh $REMOTE_ASSETS_PATH/" 2>/dev/null || true
echo ""
echo "Next steps:"
echo "1. Ensure proxmox.ipxe is in your netboot.xyz menus directory"
echo "2. Boot target machine (8GB+ RAM required) via PXE"
