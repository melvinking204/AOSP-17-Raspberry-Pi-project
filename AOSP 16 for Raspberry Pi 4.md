# Project Overview: AOSP 16 for Raspberry Pi 4

This project tracks the build and customization of Android Open Source Project (AOSP) 16 (Android 16.0.0_r4) for the Raspberry Pi 4.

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
- **Device Tree (RPi4):** [melvinking204/android_device_brcm_rpi4](https://github.com/melvinking204/android_device_brcm_rpi4)
  - *Mapped to:* `device/brcm/rpi4`
- **Vendor Tree (Astra):** [melvinking204/android_vendor_astra](https://github.com/melvinking204/android_vendor_astra)
  - *Mapped to:* `vendor/astra`

## Customizations

### 1. Boot Animation
- **Goal:** Custom logo with a "shadow sweep" loop.
- **Source Assets:** `vendor/astra/bootanimation/part0/`
- **Animation Specs:** 1920x1080 @ 30fps.
- **Build Rule:** `vendor/astra/bootanimation/Android.bp` (as a `prebuilt_etc` module).
- **Inclusion:** Added via `vendor/astra/astra.mk` using `PRODUCT_COPY_FILES` to forcefully install to `system/media/bootanimation.zip`.
- **Note:** Ensure `bootanimation.zip` is created with **zero compression** (`zip -0`).

### 2. Disabling Serial Console (Performance Fix)
The serial console hardware (`ttyS0`/UART) on the Raspberry Pi causes significant performance bottlenecks when the Android kernel streams logs to it.
To disable it and remove the Android System "Serial console enabled" warning:
1. **In `device/brcm/rpi4/BoardConfig.mk`**:
   Add `console=null` to `BOARD_KERNEL_CMDLINE` to suppress logs and the system notification.
2. **In `device/brcm/rpi4/boot/config.txt`**:
   Change `enable_uart=1` to `enable_uart=0` (or comment it out).

### 3. Image Naming & Timestamping
To prevent conflicts with multiple builds on the same day, `~/AOSP/rpi4-mkimg.sh` has been modified to include hours and minutes in the output filename.
- **Change 1:** `DATE=$(date +%Y%m%d_%H%M)`
- **Change 2:** Added automatic zipping to the end of the script using the same timestamp.

### 4. Managing Build Scripts (mkimg.sh)
The `rpi4-mkimg.sh` script in the root `~/AOSP` directory is a copy managed by `repo`. To make persistent changes and avoid losing them during `repo sync`:
1. **Modify the source:** Edit `device/brcm/rpi4/mkimg.sh`.
2. **Sync the root copy:** Run `cp device/brcm/rpi4/mkimg.sh ~/AOSP/rpi4-mkimg.sh` to use it immediately.
3. **Commit the changes:**
   ```bash
   cd ~/AOSP/device/brcm/rpi4
   git add mkimg.sh
   git commit -m "rpi4: Add hourly timestamp and auto-zip to mkimg script"
   git push origin android-16.0
   ```

### 5. Removing Default Apps (The Dummy App Method)
To keep the build lean and remove unnecessary pre-installed applications, we use a "Dummy App" (stub) approach. 
*Note: Using `PRODUCT_PACKAGES_EXCLUDE` in makefiles is highly unreliable in modern AOSP builds because transitive dependencies in Soong will pull the apps back in.*

Instead, we use the official Soong `overrides` property to trick the build system into replacing unwanted apps with a tiny, empty stub app.
1. **File:** `vendor/astra/dummy_apps/Android.bp`
2. **Method:** Create an `android_app` module that overrides the default AOSP packages.
3. **Implementation:**
   ```bp
   android_app {
       name: "AstraDummyApps",
       manifest: "AndroidManifest.xml",
       platform_apis: true,
       certificate: "platform",
       overrides: [
           "Calendar",
           "Camera2",
           "Contacts",
           "QuickSearchBox",
           "Browser2",
           "DeskClock",
       ],
   }
   ```
4. **Minimal Manifest:** Create a `vendor/astra/dummy_apps/AndroidManifest.xml` with `<application android:hasCode="false" />` to ensure it is practically empty.
5. **Inclusion:** Ensure the dummy app is added to your vendor tree build instructions (`vendor/astra/astra.mk`):
   ```makefile
   PRODUCT_PACKAGES += AstraDummyApps
   ```
6. **Rebuild:** Always run `make installclean` after modifying the `overrides` list to ensure the old apps are purged from the `out/` directory.

### 6. Device Rebranding (AstraMail)
To customize the device identity that appears in Android Settings, Google Play Services, and over Bluetooth/WiFi:
1. **File:** `device/brcm/rpi4/aosp_rpi4.mk`
2. **Changes:**
   ```makefile
   PRODUCT_BRAND := AstraMail
   PRODUCT_MODEL := AstraMail
   PRODUCT_MANUFACTURER := Starlight Unlimited
   ```
*Note: `PRODUCT_NAME` and `PRODUCT_DEVICE` were intentionally left as `aosp_rpi4` and `rpi4` to avoid breaking the AOSP build system's file path references.*

### 7. Enabling Waveshare 7-inch Touchscreen (DSI) & Hardware Rotation
To use the Waveshare 7-inch touchscreen over the DSI port with a forced 90-degree portrait orientation (including perfectly mapped touch input):
1. **Add DTBO:** Placed `vc4-kms-dsi-waveshare-panel-v2.dtbo` directly in `device/brcm/rpi4/`.
2. **File:** `device/brcm/rpi4/aosp_rpi4.mk`
   **Action:** Add to `PRODUCT_COPY_FILES` so it is built into the boot partition:
   ```makefile
   PRODUCT_COPY_FILES += \
       device/brcm/rpi4/vc4-kms-dsi-waveshare-panel-v2.dtbo:boot/overlays/vc4-kms-dsi-waveshare-panel-v2.dtbo
   ```
3. **File:** `device/brcm/rpi4/boot/config.txt`
   **Action:** Enable the overlay with hardware-level touch rotation (`swapxy=1`, `invx=1`):
   ```ini
   # Enable the hardware graphics overlay
   dtoverlay=vc4-kms-v3d
   
   # Disable firmware display initialization to prevent KMS driver crashes
   ignore_lcd=1
   
   # Enable the Waveshare 7-inch DSI overlay with touch rotation mapped
   dtoverlay=vc4-kms-dsi-waveshare-panel-v2,7_0_inch_a,swapxy=1,invx=1
   ```
4. **File:** `device/brcm/rpi4/BoardConfig.mk`
   **Action:** Pass the visual rotation instruction to the kernel cmdline.
   ```makefile
   BOARD_KERNEL_CMDLINE += video=DSI-1:panel_orientation=right
   ```
*Note: This golden configuration rotates both the visual display (via kernel video parameter) and the touch digitizer (via DTBO hardware parameters) before Android even loads, circumventing the need for Android `.idc` files completely.*

### 8. Hardware Power Button
To add hardware power button functionality to GPIO 3 and prevent conflicts:
1. **File:** `device/brcm/rpi4/boot/config.txt`
2. **Action:** Map GPIO 3 to KEY_POWER (`116`) and disable ARM I2C (`i2c_arm=off`) to prevent pin fighting.
3. **Changes:**
   ```ini
   # Disable I2C ARM to prevent conflict on GPIO 3
   dtparam=i2c_arm=off

   # Power Button on GPIO 3
   dtoverlay=gpio-key,gpio=3,active_low=1,gpio_pull=up,keycode=116,label="Power Button"
   ```

### 9. Custom Screensaver (DreamService)
To permanently enable the customized launcher screensaver out of the box (surviving clean flashes):
1. **Framework Configuration (`config.xml`):** Overrides AOSP default framework values to automatically point to the customized `LauncherScreensaverService` when the display times out.
   - **File:** `device/brcm/rpi4/overlay/AndroidRpiOverlay/res/values/config.xml`
   - **Overridden Keys:** `config_dreamsEnabledByDefault`, `config_dreamsActivatedOnSleepByDefault`, `config_dreamsDefaultComponent` (Set to `com.starlight.astralauncher/com.starlight.astralauncher.service.LauncherScreensaverService`)
2. **Settings Database Defaults (`defaults.xml`):** Forces the device to actually sleep instead of indefinitely dimming, and automatically toggles on the "Use screen saver" setting in Android.
   - **File:** `device/brcm/rpi4/overlay/SettingsProviderRpiOverlay/res/values/defaults.xml`
   - **Overridden Keys:** `def_stay_on_while_plugged_in` (Set to `false`), `def_screensaver_enabled` (Set to `true`), `def_screensaver_activate_on_sleep` (Set to `true`)
*Note: These changes were committed directly to the `melvinking204/android_device_brcm_rpi4` repository fork to ensure they override the Raspberry Vanilla defaults and survive `repo sync`.*

### 10. Automatic Device Owner Provisioning (Kiosk Mode)
To permanently set `AstraLauncher` as the Device Owner automatically on the first boot, we use a pre-seeded binary policy injection method. Modern AOSP 16's Device Policy Engine rejects traditional plaintext `device_owner_2.xml` drops, so we inject the fully compiled binary state instead.
1. **App Requirements:** `AstraLauncher` must explicitly request `<uses-permission android:name="android.permission.BIND_DEVICE_ADMIN" />` in its manifest, and its `<receiver>` tag must require the exact same permission.
2. **Priv-App Whitelist:** A `privapp-permissions-astralauncher.xml` file is placed in `vendor/astra/permissions/` to ensure the Android OS Package Manager doesn't silently strip the admin permissions from the privileged app during system boot.
3. **Binary Policy Seeding:** Because AOSP 16 breaks Device Owner policies into four separate synced database files, we extracted the four compiled Device Policy binary files (`device_owner_2.xml`, `device_policies.xml`, `device_policy_state.xml`, `device_policies_version`) from a successfully provisioned test device. These are stored in `vendor/astra/kiosk/` as `.dat` files to prevent the Soong `xmllint` processor from crashing when validating them during the `make` build.
4. **Init Script (`init.kiosk_bin.rc`):** During the `post-fs-data` boot phase of a freshly wiped device, this script copies the `.dat` files into the live `/data/system/` folder with their proper `.xml` and version file names, sets the strict `system:system` ownership and `0600` permissions, and runs `restorecon` to assign the proper SELinux contexts (`u:object_r:system_data_file:s0`).
*Note: This provisioning automation only triggers on a completely fresh `/data` partition. Any OS update or SD card flashing process that does not completely wipe `userdata` will cause the DevicePolicyManager to ignore the seeded files.*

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
3. `lunch aosp_rpi4-bp4a-userdebug`
4. **Refresh Installed Files (If modifying apps):** `make installclean`
   - *Note:* Use this when adding/removing packages to ensure they are updated in the final image without a full `make clean`.
5. `make bootimage systemimage vendorimage -j$(nproc)`
6. **Clean Old Image Files (REQUIRED before re-packaging):** `rm -f out/target/product/rpi4/RaspberryVanillaAOSP16*.img out/target/product/rpi4/RaspberryVanillaAOSP16*.zip`
7. **Package & Auto-Zip:** `./rpi4-mkimg.sh`
8. **Clean Local Downloads (Run from Local Windows PowerShell):**
   `Remove-Item -Path "C:\Users\User\Downloads\RaspberryVanillaAOSP16*" -Recurse -Force -ErrorAction SilentlyContinue`
9. **Download to Local PC (Run from Local Windows PowerShell):**
   `scp -i "C:\Users\User\.ssh\fdroid_melvin" melvin@157.180.48.159:/home/melvin/AOSP/out/target/product/rpi4/RaspberryVanillaAOSP16*.zip "C:\Users\User\Downloads\"`

