# Custom Boot Animation Guide for Raspberry Pi 4 (AOSP 16)

This document details the process and specific commands used to create and integrate a custom boot animation for the Raspberry Pi 4 build.

## 1. Asset Preparation
- **Tools:** Inkscape (SVG design), GIMP (Frame sequencing).
- **Resolution:** 1920x1080 (1080p).
- **Format:** PNG (Non-interlaced).
- **Naming Convention:** Sequential numbering (e.g., `0000.png`, `0001.png`).
- **Structure:**
  - `part0/`: First sequence (buildup/loop).
  - `desc.txt`: Configuration file.

## 2. Configuration (`desc.txt`)
Create a plain text file named `desc.txt` with the following format:
```text
1920 1080 30
p 1 0 part0
```
- `1920 1080 30`: Resolution and 30 Frames Per Second.
- `p 1 0 part0`: Play `part0` once, no pause. (Change the first number to `0` to loop indefinitely).

## 3. Remote VM Setup & Packaging
We store the custom boot animation in a dedicated vendor folder (`vendor/astra`) so it is tracked independently from the device tree.

1.  **Create the directory structure:**
    ```bash
    mkdir -p ~/AOSP/vendor/astra/bootanimation/part0
    ```
2.  **Transfer the frames (from local machine):**
    ```powershell
    scp -i "C:\Users\User\.ssh\fdroid_melvin" "C:\Users\User\StudioProjects\AOSP 16 for raspberry pi project\0000.png" melvin@157.180.48.159:~/AOSP/vendor/astra/bootanimation/part0/
    ```
3.  **Create `desc.txt` on the VM:**
    ```bash
    cat <<EOF > ~/AOSP/vendor/astra/bootanimation/desc.txt
    1920 1080 30
    p 1 0 part0
    EOF
    ```
4.  **Package the Animation:**
    **CRITICAL:** The zip file must have **ZERO compression** (Stored mode).
    ```bash
    cd ~/AOSP/vendor/astra/bootanimation
    zip -r -0 bootanimation.zip desc.txt part0
    ```
    *Verify with `unzip -v bootanimation.zip` – the "Method" must be "Stored".*

## 4. AOSP Integration (Vendor Tree)
Instead of modifying the device tree directly, we use a `prebuilt_etc` module in our custom vendor folder.

1.  **Create `Android.bp`:**
    ```bash
    cat <<EOF > ~/AOSP/vendor/astra/bootanimation/Android.bp
    prebuilt_etc {
        name: "bootanimation.zip",
        src: "bootanimation.zip",
        relative_install_path: "media",
        product_specific: true,
    }
    EOF
    ```
2.  **Create the Vendor Makefile (`astra.mk`):**
    ```bash
    cat <<EOF > ~/AOSP/vendor/astra/astra.mk
    PRODUCT_PACKAGES += \\
        bootanimation.zip
    EOF
    ```
3.  **Link to Device Tree:**
    Tell the Raspberry Pi 4 build to include your vendor makefile.
    ```bash
    echo '-include vendor/astra/astra.mk' >> ~/AOSP/device/brcm/rpi4/device.mk
    ```

## 5. Source Control (Tracking on GitHub)
Ensure your customizations are backed up and won't be lost during a `repo sync`.

**Vendor Tree (`vendor/astra`):**
```bash
cd ~/AOSP/vendor/astra
git checkout -b android-16.0
git add .
git commit -m "Add custom boot animation with Android.bp build rules"
git push -u origin android-16.0
```

**Device Tree (`device/brcm/rpi4`):**
```bash
cd ~/AOSP/device/brcm/rpi4
git checkout -b android-16.0
git add device.mk
git commit -m "Link vendor/astra customizations"
git push -u origin android-16.0
```

## 6. Building
Trigger the build to include the new assets:
```bash
cd ~/AOSP
. build/envsetup.sh
lunch aosp_rpi4-bp4a-userdebug
make systemimage -j$(nproc)
./rpi4-mkimg.sh
```

---
*Last Updated: 2024-03-26*
