# Proxmox PXE Auto-Install

Automated PXE boot installation for Proxmox VE using netboot.xyz.

## Overview

This project creates a custom initrd with the Proxmox auto-install ISO embedded, allowing fully automated PXE installations.

## Requirements

- Docker
- Proxmox VE ISO (download from https://www.proxmox.com/en/downloads)
- netboot.xyz server with TFTP
- Target machine with 8GB+ RAM

## Quick Start

1. **Place your Proxmox ISO in `input/`:**
   ```bash
   cp proxmox-ve_9.1-1.iso input/
   ```

2. **Configure your answer file:**
   ```bash
   cp answer.toml.example input/answer.toml
   # Edit input/answer.toml with your settings
   ```

3. **Build the custom initrd:**
   ```bash
   # Linux/Mac
   ./build.sh

   # Windows
   build.bat
   ```

4. **Deploy to netboot.xyz:**
   ```bash
   ./deploy.sh user@192.168.68.56 /path/to/assets
   ```

5. **Copy iPXE menu to netboot.xyz:**
   ```bash
   scp ipxe/proxmox.ipxe user@server:/path/to/menus/
   ```

## Output Files

After building, the `output/` folder contains:
- `vmlinuz` - Linux kernel
- `custom-initrd.img` - Initrd with embedded auto-install ISO

## iPXE Configuration

The `ipxe/proxmox.ipxe` file is ready to use. Update the `tftpserver` variable to match your server IP.

## Directory Structure

```
.
├── input/
│   ├── answer.toml       # Your answer file
│   └── proxmox-ve_*.iso  # Proxmox ISO
├── output/
│   ├── vmlinuz           # Kernel (after build)
│   └── custom-initrd.img # Custom initrd (after build)
├── ipxe/
│   └── proxmox.ipxe      # iPXE boot menu
├── build.sh              # Build script (Linux/Mac)
├── build.bat             # Build script (Windows)
├── deploy.sh             # Deploy to netboot.xyz
└── Dockerfile            # Build container
```

## Answer File

See `answer.toml.example` for all available options. Key settings:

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
For large files, consider using HTTP instead of TFTP.
