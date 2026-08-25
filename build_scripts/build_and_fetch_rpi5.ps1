$ErrorActionPreference = "Stop"

$SSH_KEY = "C:\Users\User\.ssh\fdroid_melvin"
$SSH_USER = "melvin@157.180.48.159"
$DOWNLOAD_DIR = "C:\Users\User\Downloads"

Write-Host "=============================================" -ForegroundColor Cyan
Write-Host "Starting Remote AOSP 17 Build for RPi 5..." -ForegroundColor Cyan
Write-Host "=============================================" -ForegroundColor Cyan

# The remote bash commands, concatenated with spaces/semicolons instead of newlines to avoid CRLF ($'\r') issues
# Also captures the exact name of the ZIP file that was generated to a temporary file on the server.
$remoteCommand = "cd ~/AOSP && source build/envsetup.sh && lunch aosp_rpi5-cp2a-userdebug && make installclean && make bootimage systemimage vendorimage -j`$(nproc) && echo 'Cleaning old images...' && rm -f out/target/product/rpi5/RaspberryVanillaAOSP17*.img out/target/product/rpi5/RaspberryVanillaAOSP17*.zip && echo 'Running mkimg script...' && cat ~/.sudo_pass | sudo -S -E ./rpi5-mkimg.sh && cd out/target/product/rpi5 && IMG_FILE=`$(ls RaspberryVanillaAOSP17*.img | head -n 1) && if [ -z `"`$IMG_FILE`" ]; then echo 'Error: No image file found!'; exit 1; fi && ZIP_FILE=`$(basename `$IMG_FILE .img).zip && echo `"Zipping `$IMG_FILE to `$ZIP_FILE...`" && zip -9 `$ZIP_FILE `$IMG_FILE && echo `$ZIP_FILE > ~/.latest_build_zip"

# Execute SSH
ssh -i $SSH_KEY $SSH_USER $remoteCommand

if ($LASTEXITCODE -ne 0) {
    Write-Host "Build or Zip process failed!" -ForegroundColor Red
    exit $LASTEXITCODE
}

Write-Host "Remote build and zip successful!" -ForegroundColor Green
Write-Host "Fetching new build..." -ForegroundColor Cyan

# Get the exact name of the generated ZIP file from the server
$zipFileName = ssh -i $SSH_KEY $SSH_USER "cat ~/.latest_build_zip"

if (-not $zipFileName) {
    Write-Host "Could not determine the generated zip file name!" -ForegroundColor Red
    exit 1
}

$zipFileName = $zipFileName.Trim()
Write-Host "Downloading $zipFileName..." -ForegroundColor Cyan

# Download the specific file
scp -i $SSH_KEY "$SSH_USER`:/home/melvin/AOSP/out/target/product/rpi5/$zipFileName" "$DOWNLOAD_DIR\"

if ($LASTEXITCODE -ne 0) {
    Write-Host "Download failed!" -ForegroundColor Red
    exit $LASTEXITCODE
}

Write-Host "Download successful!" -ForegroundColor Green
Write-Host "Unzipping file locally..." -ForegroundColor Cyan

$localZipPath = Join-Path -Path $DOWNLOAD_DIR -ChildPath $zipFileName

if (Test-Path $localZipPath) {
    Expand-Archive -Path $localZipPath -DestinationPath $DOWNLOAD_DIR -Force
    Write-Host "Unzip complete! Deleting zip file to save space..." -ForegroundColor Yellow
    Remove-Item -Path $localZipPath -Force

    Write-Host "ALL DONE! The image is ready to flash in your Downloads folder:" -ForegroundColor Green

    # Identify the exact extracted IMG name based on the zip name
    $imgFileName = $zipFileName.Replace('.zip', '.img')
    Get-ChildItem -Path "$DOWNLOAD_DIR\$imgFileName" | Select-Object Name, @{Name="Size(GB)";Expression={[math]::Round($_.Length / 1GB, 2)}}
} else {
    Write-Host "Could not find downloaded zip file locally at $localZipPath!" -ForegroundColor Red
}