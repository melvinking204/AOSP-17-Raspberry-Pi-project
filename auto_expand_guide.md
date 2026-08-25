# Auto-Expanding Userdata on Raspberry Pi AOSP 16

By default, the `mkimg.sh` script creates a fixed 15GB disk image with an MBR partition table. When flashed to a larger SD card, the partition table restricts the 3rd partition (`userdata`) to ~10GB. By shrinking the initial image to 5GB, we save significant time during flashing.

To make the OS automatically expand to fill the entire SD card on its first boot, we use a self-contained initialization script that runs in two phases:
1. **First Boot:** Calculates the true size of the SD card, computes the exact 32-bit Little-Endian byte sequence required for the new size, patches the Master Boot Record (MBR) at offset 490, and reboots.
2. **Second Boot:** Detects that the reboot finished, reads the new partition size from the kernel, and executes `resize2fs` to permanently stretch the `/data` filesystem.

Follow these steps on your remote Ubuntu build server:

## 1. Shrink the Initial Build Image
**File:** `~/AOSP/device/brcm/rpi4/mkimg.sh`
Change `IMGSIZE=15360000000` to `IMGSIZE=5368709120` (5GB). 
*Note: The fixed boot, system, vendor, and metadata partitions require roughly ~3.6GB. 5GB gives us a tiny base image that leaves a safe ~1.4GB buffer for the `userdata` placeholder so `resize2fs` has enough journal space to stretch into.*
After modifying the file, run `cp ~/AOSP/device/brcm/rpi4/mkimg.sh ~/AOSP/rpi4-mkimg.sh`.

## 2. Create the Resizer Script
**File:** `~/AOSP/vendor/astra/auto_resize/resize_userdata.sh`
```bash
#!/vendor/bin/sh

MARKER="/metadata/resize_mbr_done"
REBOOT_MARKER="/metadata/resize_reboot_done"

# PHASE 1: Patch the MBR Partition Table
if [ ! -f "$MARKER" ]; then
    touch "$MARKER"
    
    START_SECTOR=$(cat /sys/class/block/mmcblk0p3/start)
    DISK_SIZE=$(cat /sys/class/block/mmcblk0/size)
    
    if [ -z "$START_SECTOR" ] || [ -z "$DISK_SIZE" ]; then
        exit 1
    fi
    
    NEW_SIZE=$((DISK_SIZE - START_SECTOR))
    
    # Do not resize if there is less than ~500MB free space
    if [ "$NEW_SIZE" -lt 1000000 ]; then
        touch "$REBOOT_MARKER"
        exit 0
    fi
    
    # Calculate hex bytes for a 32-bit Little-Endian integer
    B1=$(printf '\\x%02x' $(( NEW_SIZE & 0xFF )))
    B2=$(printf '\\x%02x' $(( (NEW_SIZE >> 8) & 0xFF )))
    B3=$(printf '\\x%02x' $(( (NEW_SIZE >> 16) & 0xFF )))
    B4=$(printf '\\x%02x' $(( (NEW_SIZE >> 24) & 0xFF )))
    
    # Inject the 4-byte size directly into Partition 3's MBR entry (Offset 490)
    printf "$B1$B2$B3$B4" | dd of=/dev/block/mmcblk0 bs=1 seek=490 count=4 conv=notrunc
    sync
    
    # Reboot to force the kernel to read the new partition table
    setprop sys.powerctl reboot,resize
    exit 0
fi

# PHASE 2: Stretch the Ext4 Filesystem (Runs on the boot after the resize reboot)
if [ ! -f "$REBOOT_MARKER" ]; then
    touch "$REBOOT_MARKER"
    /system/bin/resize2fs /dev/block/mmcblk0p3
    exit 0
fi
```
*Make sure to run `chmod +x ~/AOSP/vendor/astra/auto_resize/resize_userdata.sh`*

## 3. Create the Initialization Service
**File:** `~/AOSP/vendor/astra/auto_resize/resize_userdata.rc`
```rc
service resize_userdata /vendor/bin/resize_userdata.sh
    class core
    user root
    group root
    oneshot
    disabled

on post-fs-data
    start resize_userdata
```

## 4. Define the Module in Soong
**File:** `~/AOSP/vendor/astra/auto_resize/Android.bp`
```bp
sh_binary {
    name: "resize_userdata.sh",
    src: "resize_userdata.sh",
    vendor: true,
    init_rc: ["resize_userdata.rc"],
}
```

## 5. Include it in your Vendor Build
**File:** `~/AOSP/vendor/astra/astra.mk`
```makefile
PRODUCT_PACKAGES += resize_userdata.sh
```

## 6. Required SELinux Policies
Android's strict SELinux rules will block the script from modifying the raw block device and rebooting the device. You **must** create these two files in your `sepolicy` directory (e.g., `~/AOSP/vendor/astra/sepolicy/`).

**File:** `~/AOSP/vendor/astra/sepolicy/file_contexts`
*(Without this, Android treats the script as a generic file and denies it execution privileges).*
```text
/(vendor|system/vendor)/bin/resize_userdata\.sh  u:object_r:resize_userdata_exec:s0
```

**File:** `~/AOSP/vendor/astra/sepolicy/resize_userdata.te`
```te
type resize_userdata, domain;
type resize_userdata_exec, exec_type, vendor_file_type, file_type;

init_daemon_domain(resize_userdata)

allow resize_userdata vendor_shell_exec:file rx_file_perms;
allow resize_userdata vendor_toolbox_exec:file rx_file_perms;
allow resize_userdata block_device:dir search;
allow resize_userdata root_block_device:blk_file rw_file_perms;
allow resize_userdata metadata_file:dir rw_dir_perms;
allow resize_userdata metadata_file:file create_file_perms;
allow resize_userdata sysfs:dir search;
allow resize_userdata sysfs:file r_file_perms;
allow resize_userdata property_socket:sock_file write;
allow resize_userdata init:unix_stream_socket connectto;
allow resize_userdata powerctl_prop:property_service set;
allow init root_block_device:blk_file write;
```
*(Make sure to include your sepolicy directory in `BOARD_VENDOR_SEPOLICY_DIRS` inside `BoardConfig.mk` if you haven't already).*

## Testing Note
If you check your storage space immediately after a fresh flash, it will reboot once at the boot logo, and upon the second boot, your Settings app will accurately report the full capacity of your SD card.