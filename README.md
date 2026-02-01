# Proxmox PXE Auto-Install

Automated PXE boot installation for Proxmox VE using netboot.xyz.

## Overview

This project creates a custom initrd with the Proxmox auto-install ISO embedded, allowing fully automated PXE installations.

## Requirements

- Docker
- Proxmox VE ISO (download from https://www.proxmox.com/en/downloads)
- netboot.xyz server with TFTP/HTTP
- Target machine with 8GB+ RAM

## Quick Start

1. **Place your Proxmox ISO in `input/`:**
   ```bash
   cp proxmox-ve_9.1-1.iso input/
   ```

2. **Configure your answer file:**
   ```bash
   cp templates/answer.toml.template input/answer.toml
   # Edit input/answer.toml with your settings
   ```

3. **Configure your environment (optional):**
   ```bash
   cp default.env .env
   # Edit .env with your network boot server settings
   ```

4. **Build the custom initrd:**
   ```bash
   # Linux/Mac
   ./build.sh

   # Windows (PowerShell)
   .\build.ps1
   ```

5. **Deploy to netboot.xyz:**
   ```bash
   # Copy assets
   scp -r output/assets/* user@server:/path/to/netboot/assets/

   # Copy menus
   scp -r output/menus/* user@server:/path/to/netboot/menus/
   ```

## Output Files

After building, the `output/` folder contains:

```
output/
├── assets/
│   ├── vmlinuz           # Linux kernel
│   └── custom-initrd.img # Initrd with embedded auto-install ISO
└── menus/
    └── proxmox.ipxe      # Generated iPXE boot menu
```

## Directory Structure

```
.
├── input/
│   ├── answer.toml          # Your answer file
│   └── proxmox-ve_*.iso     # Proxmox ISO
├── output/
│   ├── assets/              # Kernel and initrd (after build)
│   └── menus/               # Generated iPXE menu (after build)
├── templates/
│   ├── answer.toml.template # Answer file template
│   └── proxmox.ipxe.template# iPXE menu template
├── scripts/
│   └── build-initrd.sh      # Main build script (runs in Docker)
├── build.sh                 # Build script (Linux/Mac)
├── build.ps1                # Build script (Windows PowerShell)
├── deploy.sh                # Deploy to netboot.xyz
├── default.env              # Default configuration
├── .env                     # Your configuration (create from default.env)
└── Dockerfile               # Build container
```

## Configuration

Copy `default.env` to `.env` and customize as needed:

```bash
cp default.env .env
```

### Available Options

| Variable | Default | Description |
|----------|---------|-------------|
| `INPUT_DIR` | `/input` | Input directory inside container |
| `OUTPUT_DIR` | `/output` | Output directory inside container |
| `WORK_DIR` | `/work` | Working directory inside container |
| `ANSWER_FILE` | `/input/answer.toml` | Path to answer file |
| `ISO_PATTERN` | `*.iso` | Pattern to match ISO file |
| `OUTPUT_KERNEL` | `vmlinuz` | Output kernel filename |
| `OUTPUT_INITRD` | `custom-initrd.img` | Output initrd filename |
| `FETCH_FROM` | `iso` | Answer file fetch mode (`iso`, `http`, `partition`) |
| `ZSTD_LEVEL` | `19` | Compression level (1-19, higher = smaller) |
| `BOOT_SERVER_URL` | `tftp://192.168.68.56` | Boot server URL (TFTP or HTTP) |
| `PVE_VERSION` | `9.1-1` | Proxmox version (displayed in menu) |
| `ASSETS_PATH` | `assets` | Path to assets on boot server |
| `MENUS_PATH` | `menus` | Path to menus on boot server |

### Example Configurations

**Faster builds (less compression):**
```bash
ZSTD_LEVEL=10
```

**Custom boot server:**
```bash
BOOT_SERVER_URL=http://192.168.1.100:8080
ASSETS_PATH=pxe/proxmox
```

**Custom output filenames:**
```bash
OUTPUT_KERNEL=pve-kernel
OUTPUT_INITRD=pve-initrd.img
```

## Answer File

See `templates/answer.toml.template` for all available options. Key settings:

```toml
[global]
keyboard = "en-us"
country = "us"
fqdn = "pve.example.com"
mailto = "admin@example.com"
timezone = "America/New_York"
root_password = "your-secure-password"

[network]
source = "from-dhcp"

[disk-setup]
filesystem = "ext4"
disk_list = ["sda"]
```

## Memory Requirements

The target machine needs **8GB+ RAM** to load the ~1.8GB initrd during PXE boot.

## Troubleshooting

### "No space left on device" during PXE boot
Increase RAM on target machine to 8GB+.

### "Exec format error"
Ensure the iPXE file has `#!ipxe` as the first line with no leading spaces.

### TFTP timeout
For large files, consider using HTTP instead of TFTP by setting `BOOT_SERVER_URL=http://your-server`.
