#!/bin/bash
set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# Default values
SSH_TARGET=""
ASSETS_PATH="/opt/netboot/assets"
MENUS_PATH="/var/lib/docker/volumes/*/menus"

usage() {
    echo "Usage: $0 <user@host> [options]"
    echo ""
    echo "Deploy Proxmox PXE files to netboot.xyz server"
    echo ""
    echo "Arguments:"
    echo "  user@host          SSH target (e.g., root@192.168.68.56)"
    echo ""
    echo "Options:"
    echo "  -a, --assets PATH  Assets directory on remote (default: $ASSETS_PATH)"
    echo "  -m, --menus PATH   Menus directory on remote (default: auto-detect)"
    echo "  -h, --help         Show this help"
    echo ""
    echo "Example:"
    echo "  $0 root@192.168.68.56"
    echo "  $0 root@192.168.68.56 -a /srv/tftp/assets"
    exit 1
}

# Parse arguments
while [[ $# -gt 0 ]]; do
    case $1 in
        -a|--assets)
            ASSETS_PATH="$2"
            shift 2
            ;;
        -m|--menus)
            MENUS_PATH="$2"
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

# Check output files exist
if [[ ! -f "$SCRIPT_DIR/output/vmlinuz" ]] || [[ ! -f "$SCRIPT_DIR/output/custom-initrd.img" ]]; then
    echo "ERROR: Output files not found. Run build.sh first."
    exit 1
fi

echo "=== Deploying Proxmox PXE Files ==="
echo "Target: $SSH_TARGET"
echo "Assets: $ASSETS_PATH"
echo ""

# Create remote directories
echo "Creating remote directories..."
ssh "$SSH_TARGET" "mkdir -p $ASSETS_PATH"

# Copy assets
echo "Copying vmlinuz..."
scp "$SCRIPT_DIR/output/vmlinuz" "$SSH_TARGET:$ASSETS_PATH/"

echo "Copying custom-initrd.img (this may take a while)..."
scp "$SCRIPT_DIR/output/custom-initrd.img" "$SSH_TARGET:$ASSETS_PATH/"

# Try to find and copy iPXE menu
echo ""
echo "Copying iPXE menu..."
if [[ -n "$MENUS_PATH" ]]; then
    # Try to auto-detect menus path
    DETECTED_PATH=$(ssh "$SSH_TARGET" "ls -d $MENUS_PATH 2>/dev/null | head -1" || echo "")
    if [[ -n "$DETECTED_PATH" ]]; then
        scp "$SCRIPT_DIR/ipxe/proxmox.ipxe" "$SSH_TARGET:$DETECTED_PATH/"
        echo "iPXE menu copied to: $DETECTED_PATH"
    else
        echo "WARN: Could not auto-detect menus path"
        echo "Please manually copy ipxe/proxmox.ipxe to your menus directory"
    fi
fi

echo ""
echo "=== Deployment Complete ==="
echo ""
echo "Files deployed:"
ssh "$SSH_TARGET" "ls -lh $ASSETS_PATH/"
echo ""
echo "Next steps:"
echo "1. Ensure proxmox.ipxe is in your netboot.xyz menus directory"
echo "2. Update the tftpserver IP in proxmox.ipxe if needed"
echo "3. Boot target machine (8GB+ RAM required) via PXE"
