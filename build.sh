#!/bin/bash
set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

echo "=== Proxmox PXE Auto-Install Builder ==="
echo ""

# Check for input files
if ! ls "$SCRIPT_DIR/input/"*.iso 1>/dev/null 2>&1; then
    echo "ERROR: No ISO file found in input/"
    echo "Please place a Proxmox VE ISO in the input directory"
    exit 1
fi

if [[ ! -f "$SCRIPT_DIR/input/answer.toml" ]]; then
    echo "ERROR: No answer.toml found in input/"
    echo "Please copy answer.toml.example to input/answer.toml and edit it"
    exit 1
fi

# Create output directory
mkdir -p "$SCRIPT_DIR/output"

# Build Docker image
echo "Building Docker image..."
docker build -t proxmox-pxe-builder "$SCRIPT_DIR"

# Run build
echo "Running build..."
docker run --rm \
    -v "$SCRIPT_DIR/input:/input:ro" \
    -v "$SCRIPT_DIR/output:/output" \
    proxmox-pxe-builder

echo ""
echo "=== Build complete! ==="
echo "Output files are in: $SCRIPT_DIR/output/"
ls -lh "$SCRIPT_DIR/output/"
