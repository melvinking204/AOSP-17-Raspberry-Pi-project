# Project Overview: AOSP 17 for Raspberry Pi 5

This project tracks the build and customization of Android Open Source Project (AOSP) 17 (Android 17.0.0_r1) for the Raspberry Pi 5.

## Project Foundation
This build is based on the following upstream components:
- **AOSP 17 Source:** Official Android Open Source Project manifest (`android-17.0.0_r1`).
- **Raspberry Vanilla:** The project utilizes the [Raspberry Vanilla](https://github.com/raspberry-vanilla) local manifests and device trees, which provide the necessary HALs, kernel configurations, and build scripts specifically for Raspberry Pi hardware.
- **Mesa3D & DRM/HWComposer:** Uses the RPi-specific Mesa3D graphics stack and hardware composer for GPU acceleration.

## Connection Details
To access the remote build environment:
- **SSH Command:** `ssh -i "C:\Users\User\.ssh\fdroid_melvin" melvin@157.180.48.159`
- **Work Directory:** `~/AOSP`

## Build Environment
- **OS:** Ubuntu 22.04 LTS (Remote VM)
- **AOSP Branch:** `android-17.0.0_r1`
- **Initialization Command:** `repo init -u https://android.googlesource.com/platform/manifest -b android-17.0.0_r1`
- **Local Manifest Path:** `~/AOSP/.repo/local_manifests/manifest_brcm_rpi.xml`
- **Target CPU:** Cortex-A76 (armv8-a)

## Repository Tracking (GitHub)
We use a custom local manifest to track forks and private vendor files.
- **Manifest Setup:** Uses `ssh://git@github.com/` as the fetch URL to allow authenticated pushes.
- **Device Tree (RPi5):** [melvinking204/android_device_brcm_rpi5](https://github.com/melvinking204/android_device_brcm_rpi5) (Branch: `android-17.0`)
  - *Mapped to:* `device/brcm/rpi5`
- **Vendor Tree (Astra):** [melvinking204/android_vendor_astra](https://github.com/melvinking204/android_vendor_astra) (Branch: `android-17.0`)
  - *Mapped to:* `vendor/astra`

### Source Editing Workflow (Windows to Linux)
When making deep edits to `Android.bp`, `.mk`, or shell scripts, it is safest to edit them locally in your IDE and copy them back to the Linux build server to avoid missing dependencies or messy Vim edits over SSH.

1. **Pull the file to Windows:**
   ```powershell
   scp -i "C:\Users\User\.ssh\fdroid_melvin" melvin@157.180.48.159:~/AOSP/path/to/file.mk "C:\Users\User\StudioProjects\AOSP 16 for raspberry pi project\file.mk"
   ```
2. **Edit the file in your local IDE.**
3. **Push the file back to Linux:**
   ```powershell
   scp -i "C:\Users\User\.ssh\fdroid_melvin" "C:\Users\User\StudioProjects\AOSP 16 for raspberry pi project\file.mk" melvin@157.180.48.159:~/AOSP/path/to/file.mk
   ```
4. **Fix Windows CRLF (`\r\n`) Line Endings:**
   Windows IDEs inject carriage returns that will crash Android's `Soong` build system (especially on shell scripts and `.bp`/`.mk` files). Always strip them on the server:
   ```bash
   ssh -i "C:\Users\User\.ssh\fdroid_melvin" -o StrictHostKeyChecking=no melvin@157.180.48.159 "sed -i 's/\r$//' ~/AOSP/path/to/file.mk"
   ```

## Customizations & RPi 5 Migration Notes

### 1. Boot Animation
- **Goal:** Custom logo with a "shadow sweep" loop.
- **Source Assets:** `vendor/astra/bootanimation/part0/`
- **Animation Specs:** 1920x1080 @ 30fps.
- **Build Rule:** `vendor/astra/bootanimation/Android.bp` (as a `prebuilt_etc` module).
- **Inclusion:** Added via `vendor/astra/astra.mk` using `PRODUCT_COPY_FILES`.

### 2. Disabling Serial Console (Performance Fix) **(TO-DO)**
*Note: Needs validation on RPi 5 architecture.*
To suppress the Android System "Serial console enabled" warning and reduce kernel log bottleneck:
1. **In `device/brcm/rpi5/BoardConfig.mk`**: Add `console=null` to `BOARD_KERNEL_CMDLINE`.
2. **In `device/brcm/rpi5/boot/config.txt`**: Disable UART (`enable_uart=0`).

### 3. Image Naming & Timestamping
`~/AOSP/rpi5-mkimg.sh` has been modified to include hours and minutes in the output filename to prevent conflicts.
- **Change:** `DATE=$(date +%Y%m%d_%H%M)` and added automatic zipping at script completion.

### 4. Managing Build Scripts (mkimg.sh)
To make persistent changes avoiding `repo sync` loss:
1. **Modify the source:** Edit `device/brcm/rpi5/mkimg.sh`.
2. **Sync the root copy:** Run `cp device/brcm/rpi5/mkimg.sh ~/AOSP/rpi5-mkimg.sh`.
3. **Commit to fork:** Commit to `melvinking204/android_device_brcm_rpi5`.

### 5. Removing Default Apps (The Dummy App Method)
Used `vendor/astra/dummy_apps/Android.bp` with the `overrides` property to trick Soong into replacing unwanted default AOSP apps with a blank stub, surviving transitive dependencies.

### 6. Device Rebranding (AstraMail)
*Note: Ensure these values are moved over to the new RPi 5 mk files.*
Modified `device/brcm/rpi5/aosp_rpi5.mk`:
```makefile
PRODUCT_BRAND := AstraMail
PRODUCT_MODEL := AstraMail
PRODUCT_MANUFACTURER := Starlight Networks
```

### 7. Enabling Waveshare 7-inch Touchscreen (DSI) & Hardware Rotation
- **Goal:** Enable the Waveshare display and force a 90-degree portrait hardware rotation (for both visual UI and touch input mappings) out of the box.
- **Implementation:**
  1. The new RP1 architecture on RPi 5 cleanly supports the native `vc4-kms-dsi-waveshare-panel-v2.dtbo` directly in the KMS stack.
  2. In `boot/config.txt`: Disabled standard LCD (`ignore_lcd=1` removed) and explicitly loaded the overlay with swapped coordinates (`dtoverlay=vc4-kms-dsi-waveshare-panel-v2,7_0_inch_a,swapxy=1,invx=1`).
  3. In `BoardConfig.mk`: Added `video=DSI-1:panel_orientation=right video=DSI-2:panel_orientation=right` to `BOARD_KERNEL_CMDLINE` to apply the layout rotation hardware-wide without breaking the display server.

### 8. Hardware Power Button **(TO-DO)**
⚠️ **RPi 5 MIGRATION WARNING (RP1 Southbridge):** GPIO routing goes through the RP1 chip.
- **Action Required:** Verify `dtoverlay=gpio-key,gpio=3` syntax and behavior matches RPi 4 expectations on the new hardware architecture.

### 9. Automatic Device Owner Provisioning (Kiosk Mode)
- **Goal:** Automatically set `AstraLauncher` as the Device Owner for kiosk mode provisioning out of the box.
- **Implementation:** 
  1. Extracted AOSP 17 compatible `device_policies*.xml` files and converted them to binary `.dat` blobs in `vendor/astra/kiosk/`.
  2. Provisioning is executed on boot via `init.kiosk_bin.rc`.
  3. Enabled in `astra.mk` via `PRODUCT_COPY_FILES`.

### 10. Userdata Partition Resizing
Includes `resize_userdata.rc` and `resize_userdata.sh` in the vendor tree to automatically expand the `/data` partition on first boot, utilizing the full capacity of the flashed SD card.

## Build Workflow
1. `cd ~/AOSP`
2. `. build/envsetup.sh`
3. `lunch aosp_rpi5-cp2a-userdebug`
4. **Refresh Installed Files:** `make installclean` (if apps/permissions changed).
5. `make bootimage systemimage vendorimage -j$(nproc)`
6. **Clean Old Image Files:** `rm -f out/target/product/rpi5/RaspberryVanillaAOSP17*.img out/target/product/rpi5/RaspberryVanillaAOSP17*.zip`
7. **Package & Auto-Zip:** `./rpi5-mkimg.sh`
8. **Clean Local Downloads (Windows PowerShell):**
   `Remove-Item -Path "C:\Users\User\Downloads\RaspberryVanillaAOSP17*" -Recurse -Force -ErrorAction SilentlyContinue`
9. **Download to Local PC (Windows PowerShell):**
   `scp -i "C:\Users\User\.ssh\fdroid_melvin" melvin@157.180.48.159:/home/melvin/AOSP/out/target/product/rpi5/RaspberryVanillaAOSP17*.zip "C:\Users\User\Downloads\"`
