@echo off
REM ============================================================================
REM  OneMarketStartup — Windows one-click INSTALLER for the Ubuntu VM.
REM
REM  Double-click this file (or run it in Command Prompt). It copies the repo
REM  into the VM and runs the full installer there (packages, DB, Apache,
REM  systemd service, firewall, DNS). Run once, or after major changes.
REM
REM  ONE-TIME setup in the Ubuntu VM (do this manually first, in the VM):
REM    sudo apt update && sudo apt install -y openssh-server
REM    echo "$USER ALL=(ALL) NOPASSWD:ALL" | sudo tee /etc/sudoers.d/$USER
REM  And one-time on Windows (so you aren't asked for a password each run):
REM    ssh-keygen -t ed25519
REM    type %USERPROFILE%\.ssh\id_ed25519.pub | ssh ubuntu@192.168.29.89 "mkdir -p ~/.ssh && cat >> ~/.ssh/authorized_keys"
REM
REM  >>> EDIT the two lines below to match your VM <<<
setlocal
set VM_USER=cyboy
set VM_IP=192.168.29.89

set REMOTE_DIR=~/onemarketstartup
set VM=%VM_USER%@%VM_IP%
set SRC=%~dp0

echo ====================================
echo  OneMarketStartup installer (Windows -^> VM)
echo ====================================
echo Target: %VM%:%REMOTE_DIR%
echo.

where ssh >nul 2>nul || (echo ERROR: ssh not found. Open "Apps ^& features" ^> Optional features ^> add OpenSSH Client. & pause & exit /b 1)

echo [1/3] Ensuring remote folder exists...
ssh -o StrictHostKeyChecking=accept-new %VM% "mkdir -p %REMOTE_DIR%" || (echo SSH failed - check VM_USER/VM_IP and that openssh-server is installed in the VM. & pause & exit /b 1)

echo [2/3] Copying files to the VM (web, node-api, deploy, schema, scripts)...
scp -r -o StrictHostKeyChecking=accept-new "%SRC%web" "%SRC%node-api" "%SRC%deploy" "%SRC%schema.sql" "%SRC%install.sh" "%SRC%start.sh" %VM%:%REMOTE_DIR%/ || (echo Copy failed. & pause & exit /b 1)

echo [3/3] Running installer on the VM (this takes a few minutes on first run)...
ssh -t %VM% "sudo bash %REMOTE_DIR%/install.sh"

echo.
echo ====================================
echo  Done. Site: http://%VM_IP%/
echo ====================================
pause