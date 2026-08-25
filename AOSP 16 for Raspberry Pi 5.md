# Project Overview: AOSP 16 for Raspberry Pi 5

This project tracks the build and customization of Android Open Source Project (AOSP) 16 (Android 16.0.0_r4) for the Raspberry Pi 5.

## Project Foundation
This build is based on the following upstream components:
- **AOSP 16 Source:** Official Android Open Source Project manifest (`android-16.0.0_r4`).
- **Raspberry Vanilla:** The project utilizes the [Raspberry Vanilla](https://github.com/raspberry-vanilla) local manifests and device trees, which provide the necessary HALs, kernel configurations, and build scripts specifically for Raspberry Pi hardware.
- **Mesa3D & DRM/HWComposer:** Uses the RPi-specific Mesa3D graphics stack and hardware composer for GPU acceleration.

## Connection Details
To access the remote build environment:
- **SSH Command:** `ssh -i "C:\Users\User\.ssh\fdroid_melvin" melvin@157.180.48.159`
- **Work Directory:** `~/AOSP`

## Build Environment
- **OS:** Ubuntu 22.04 LTS (Remote VM)
- **AOSP Branch:** `android-16.0.0_r4`
- **Initialization Command:** `repo init -u https://android.googlesource.com/platform/manifest -b android-16.0.0_r4`
- **Local Manifest Path:** `~/AOSP/.repo/local_manifests/manifest_brcm_rpi.xml`
- **Status:** Sync Completed Successfully (2024-03-26)

## Repository Tracking (GitHub)
We use a custom local manifest to track forks and private vendor files.
- **Manifest Setup:** Uses `ssh://git@github.com/` as the fetch URL to allow authenticated pushes.
- **Device Tree (RPi5):** [melvinking204/android_device_brcm_rpi5](https://github.com/melvinking204/android_device_brcm_rpi5)
  - *Mapped to:* `device/brcm/rpi5`
- **Vendor Tree (Astra):** [melvinking204/android_vendor_astra](https://github.com/melvinking204/android_vendor_astra)
  - *Mapped to:* `vendor/astra`

## Customizations

### 1. Boot Animation
- **Goal:** Custom logo with a "shadow sweep" loop.
- **Source Assets:** `vendor/astra/bootanimation/part0/`
- **Animation Specs:** 1920x1080 @ 30fps.
- **Build Rule:** `vendor/astra/bootanimation/Android.bp` (as a `prebuilt_etc` module).
- **Inclusion:** Enabled in RPi5 by appending `-include vendor/astra/astra.mk` inside `device/brcm/rpi5/device.mk`. This automatically sets up the `PRODUCT_COPY_FILES` constraint to forcefully install to `system/media/bootanimation.zip`.
- **Note:** The addition of `astra.mk` also inherits other basic vendor customizations (Dummy Apps, Launcher, etc.).

### 2. Disabling Serial Console (Performance Fix)
- **Goal:** Suppress logs and the system notification "Serial console enabled" to avoid I/O bottlenecks.
- **Implementation:** In `device/brcm/rpi5/BoardConfig.mk`, `BOARD_KERNEL_CMDLINE` was updated to explicitly pass `console=null` instead of streaming kernel text down `ttyAMA10`.
- **Note:** Unlike the Pi 4, `enable_uart=1` is not set by default in the Pi 5 `config.txt` template from upstream, so no changes were needed in the boot config files!

### 3. Image Script Upgrades
- **Goal:** Update `mkimg.sh` to embed hour/minute timestamps into output images and auto-compress the final generated `.img` so it is easier to download from the server.
- **Implementation:** Modified the `DATE` variable mapping inside `device/brcm/rpi5/mkimg.sh` to pull `%Y%m%d_%H%M` and appended a routine at the script's end to call `zip -9` and automatically `rm` the uncompressed `.img` to save disk space.

### 4. Removing Default Apps (The Dummy App Method)
- **Goal:** Keep the build lean and remove unnecessary pre-installed applications by overriding them with a tiny, empty stub app.
- **Status:** Already ported! 
- **Implementation:** Because your `AstraDummyApps` overrides (`Calendar`, `Camera2`, `Contacts`, `QuickSearchBox`, `Browser2`, `DeskClock`) are configured centrally in `vendor/astra/dummy_apps/Android.bp` and hooked into `vendor/astra/astra.mk`, the RPi 5 automatically inherited this behavior the moment we added the `astra.mk` include in Step 1. The apps were actively stripped out of the image you just downloaded.

### 5. Enabling Waveshare 7-inch Touchscreen (DSI) & Hardware Rotation
- **Goal:** Enable the Waveshare display and force a 90-degree portrait hardware rotation (for both visual UI and touch input mappings) out of the box.
- **Implementation:**
  1. Copied `vc4-kms-dsi-waveshare-panel-v2.dtbo` from the RPi 4 tree over to the RPi 5 tree.
  2. In `aosp_rpi5.mk`: Hooked it into `PRODUCT_COPY_FILES` to place it in the boot overlays directory on compile.
  3. In `boot/config.txt`: Disabled standard LCD (`ignore_lcd=1`) and explicitly loaded the overlay with swapped coordinates (`dtoverlay=vc4-kms-dsi-waveshare-panel-v2,7_0_inch_a,swapxy=1,invx=1`).
  4. In `BoardConfig.mk`: Added `video=DSI-1:panel_orientation=right` to `BOARD_KERNEL_CMDLINE` to apply the layout rotation.

### 6. Device Rebranding (AstraMail)
- **Goal:** Customize the device identity that appears in Android Settings, Google Play Services, and over Bluetooth/WiFi broadcasts to display "AstraMail" instead of "Raspberry Pi".
- **Implementation:** Modified `device/brcm/rpi5/aosp_rpi5.mk` to assign `PRODUCT_BRAND`, `PRODUCT_MODEL`, and `PRODUCT_MANUFACTURER` to AstraMail variables. `PRODUCT_NAME` and `PRODUCT_DEVICE` were left untouched to prevent breaking build scripts.

### 10. Automatic Device Owner Provisioning (Kiosk Mode)
- **Goal:** Force Android to silently elevate AstraLauncher as the DeviceOwner on a fresh boot using the undocumented binary policy injection method.
- **Status:** Already ported!
- **Implementation:** Just like the Dummy Apps, the kiosk provisioning logic is safely isolated inside `vendor/astra/kiosk/` and hooked globally via `vendor/astra/astra.mk`.
  - The binary XML templates (`device_owner_bin.dat`, `device_policies_bin.dat`, etc.) are packaged into `/vendor/etc/` via `PRODUCT_COPY_FILES`.
  - The `init.kiosk_bin.rc` file is packaged into `/system/etc/init/`.
  - The `privapp-permissions-astralauncher.xml` ensures AstraLauncher isn't blocked by the OS during boot.
  - Because `device/brcm/rpi5/device.mk` explicitly includes `astra.mk`, the RPi 5 build automatically gains the exact same zero-touch kiosk provisioning flow as the RPi 4!

## Source Control Workflow
To ensure customizations are not lost during `repo sync`:
1. **Syncing:** Use `repo sync -c -j4 --no-clone-bundle --no-tags` to update.
2. **Making Changes:** Run `repo start <branch_name> .` inside the project folder before editing.
3. **Handling Detached HEAD:** If changes were made without `repo start`, use `git checkout -b android-16.0` before committing/pushing.
4. **Pushing:** Use `git push origin android-16.0`. 
   - *Note:* Add the origin remote if missing: `git remote add origin git@github.com:melvinking204/<repo_name>.git`.

## Troubleshooting & Fixes (Critical History)
- **Issue: HTTP 429 (Rate Limit):** Occurs during `repo sync` with high thread counts.
  - *Fix:* Wait 10 minutes and sync with `-j4`.
- **Issue: GitHub Authentication Failed:** `repo` cannot handle interactive prompts.
  - *Fix:* Use SSH in local manifest (`fetch="ssh://git@github.com/"`).
- **Issue: Permission Denied (Deploy Key):** GitHub Deploy Keys are repo-specific.
  - *Fix:* Use a **Personal SSH Key** in your GitHub account settings to allow access to multiple repositories.
- **Issue: fatal: not a git repository:** Corrupted metadata during interrupted syncs.
  - *Fix:* Delete metadata in **BOTH** `.repo/projects/<path>.git` AND `.repo/project-objects/<path>.git`, delete the source folder, then re-sync.
- **Issue: couldn't find remote ref:** Branch missing on GitHub.
  - *Fix:* Push an initial commit to the branch (e.g., `android-16.0`) on GitHub first.

## Build Workflow
1. `cd ~/AOSP`
2. `. build/envsetup.sh`
3. `lunch aosp_rpi5-trunk_staging-userdebug`
4. **Refresh Installed Files (If modifying apps):** `make installclean`
   - *Note:* Use this when adding/removing packages to ensure they are updated in the final image without a full `make clean`.
5. `make bootimage systemimage vendorimage -j$(nproc)`
6. **Clean Old Image Files (REQUIRED before re-packaging):** `rm -f out/target/product/rpi5/RaspberryVanillaAOSP16*.img out/target/product/rpi5/RaspberryVanillaAOSP16*.zip`
7. **Package & Auto-Zip:** `~/AOSP/device/brcm/rpi5/mkimg.sh`
8. **Clean Local Downloads (Run from Local Windows PowerShell):**
   `Remove-Item -Path "C:\Users\User\Downloads\RaspberryVanillaAOSP16*" -Recurse -Force -ErrorAction SilentlyContinue`
9. **Download to Local PC (Run from Local Windows PowerShell):**
   `scp -i "C:\Users\User\.ssh\fdroid_melvin" melvin@157.180.48.159:/home/melvin/AOSP/out/target/product/rpi5/RaspberryVanillaAOSP16*.zip "C:\Users\User\Downloads\"`
