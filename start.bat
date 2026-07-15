@echo off
REM ============================================================================
REM  OneMarketStartup — Windows one-click START for the Ubuntu VM.
REM
REM  Use this AFTER editing files on Windows: it syncs the latest files into the
REM  VM and restarts the API so your changes go live. Double-click to run.
REM
REM  Requires the one-time SSH setup from install.bat (openssh-server in the VM
REM  + SSH key + passwordless sudo).
REM
REM  >>> EDIT the two lines below to match your VM (same as install.bat) <<<
setlocal
set VM_USER=cyboy
set VM_IP=192.168.29.89

set REMOTE_DIR=~/onemarketstartup
set VM=%VM_USER%@%VM_IP%
set SRC=%~dp0

echo ====================================
echo  OneMarketStartup start (sync + run on VM)
echo ====================================
echo Target: %VM%:%REMOTE_DIR%
echo.

where ssh >nul 2>nul || (echo ERROR: ssh not found. Add the OpenSSH Client optional feature in Windows. & pause & exit /b 1)

echo [1/2] Syncing latest files to the VM...
ssh -o StrictHostKeyChecking=accept-new %VM% "mkdir -p %REMOTE_DIR%" || (echo SSH failed - check VM_USER/VM_IP. & pause & exit /b 1)
scp -r -o StrictHostKeyChecking=accept-new "%SRC%web" "%SRC%node-api" "%SRC%deploy" "%SRC%schema.sql" "%SRC%install.sh" "%SRC%start.sh" %VM%:%REMOTE_DIR%/ || (echo Copy failed. & pause & exit /b 1)

echo [2/2] Deploying + restarting the API on the VM...
ssh -t %VM% "sudo bash %REMOTE_DIR%/start.sh deploy"

echo.
echo ====================================
echo  Live. Site: http://%VM_IP%/
echo ====================================
pause