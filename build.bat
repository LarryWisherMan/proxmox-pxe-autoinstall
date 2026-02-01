@echo off
setlocal

set "SCRIPT_DIR=%~dp0"

echo === Proxmox PXE Auto-Install Builder ===
echo.

REM Create output directory
if not exist "%SCRIPT_DIR%output" mkdir "%SCRIPT_DIR%output"

REM Build Docker image
echo Building Docker image...
docker build -t proxmox-pxe-builder "%SCRIPT_DIR%"

REM Run build
echo Running build...
docker run --rm ^
    -v "%SCRIPT_DIR%input:/input:ro" ^
    -v "%SCRIPT_DIR%output:/output" ^
    proxmox-pxe-builder

echo.
echo === Build complete! ===
echo Output files are in: %SCRIPT_DIR%output\
dir "%SCRIPT_DIR%output"

endlocal
pause
