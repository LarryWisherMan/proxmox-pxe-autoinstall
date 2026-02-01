#!/bin/bash
set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

echo "=== Proxmox PXE Auto-Install Builder ==="
echo ""

# Load environment file if it exists
ENV_FILE=""
if [[ -f "$SCRIPT_DIR/.env" ]]; then
    ENV_FILE="$SCRIPT_DIR/.env"
    echo "Loading configuration from .env"
elif [[ -f "$SCRIPT_DIR/default.env" ]]; then
    ENV_FILE="$SCRIPT_DIR/default.env"
    echo "Loading configuration from default.env"
fi

if [[ -n "$ENV_FILE" ]]; then
    # Export variables from env file (ignore comments and empty lines)
    set -a
    source <(grep -v '^\s*#' "$ENV_FILE" | grep -v '^\s*$')
    set +a
fi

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

# Build docker run command with environment variables
DOCKER_ENV_ARGS=""
[[ -n "$INPUT_DIR" ]] && DOCKER_ENV_ARGS="$DOCKER_ENV_ARGS -e INPUT_DIR=$INPUT_DIR"
[[ -n "$OUTPUT_DIR" ]] && DOCKER_ENV_ARGS="$DOCKER_ENV_ARGS -e OUTPUT_DIR=$OUTPUT_DIR"
[[ -n "$WORK_DIR" ]] && DOCKER_ENV_ARGS="$DOCKER_ENV_ARGS -e WORK_DIR=$WORK_DIR"
[[ -n "$TEMPLATES_DIR" ]] && DOCKER_ENV_ARGS="$DOCKER_ENV_ARGS -e TEMPLATES_DIR=$TEMPLATES_DIR"
[[ -n "$ANSWER_FILE" ]] && DOCKER_ENV_ARGS="$DOCKER_ENV_ARGS -e ANSWER_FILE=$ANSWER_FILE"
[[ -n "$ISO_PATTERN" ]] && DOCKER_ENV_ARGS="$DOCKER_ENV_ARGS -e ISO_PATTERN=$ISO_PATTERN"
[[ -n "$OUTPUT_KERNEL" ]] && DOCKER_ENV_ARGS="$DOCKER_ENV_ARGS -e OUTPUT_KERNEL=$OUTPUT_KERNEL"
[[ -n "$OUTPUT_INITRD" ]] && DOCKER_ENV_ARGS="$DOCKER_ENV_ARGS -e OUTPUT_INITRD=$OUTPUT_INITRD"
[[ -n "$FETCH_FROM" ]] && DOCKER_ENV_ARGS="$DOCKER_ENV_ARGS -e FETCH_FROM=$FETCH_FROM"
[[ -n "$ZSTD_LEVEL" ]] && DOCKER_ENV_ARGS="$DOCKER_ENV_ARGS -e ZSTD_LEVEL=$ZSTD_LEVEL"
[[ -n "$BOOT_SERVER_URL" ]] && DOCKER_ENV_ARGS="$DOCKER_ENV_ARGS -e BOOT_SERVER_URL=$BOOT_SERVER_URL"
[[ -n "$PVE_VERSION" ]] && DOCKER_ENV_ARGS="$DOCKER_ENV_ARGS -e PVE_VERSION=$PVE_VERSION"
[[ -n "$ASSETS_PATH" ]] && DOCKER_ENV_ARGS="$DOCKER_ENV_ARGS -e ASSETS_PATH=$ASSETS_PATH"
[[ -n "$MENUS_PATH" ]] && DOCKER_ENV_ARGS="$DOCKER_ENV_ARGS -e MENUS_PATH=$MENUS_PATH"

# Run build
echo "Running build..."
docker run --rm -t \
    -v "$SCRIPT_DIR/input:/input:ro" \
    -v "$SCRIPT_DIR/output:/output" \
    -v "$SCRIPT_DIR/templates:/templates:ro" \
    $DOCKER_ENV_ARGS \
    proxmox-pxe-builder

echo ""
echo "=== Build complete! ==="
echo "Output files are in: $SCRIPT_DIR/output/"
ls -lh "$SCRIPT_DIR/output/"
