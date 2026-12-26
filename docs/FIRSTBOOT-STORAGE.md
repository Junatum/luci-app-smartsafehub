# AX3000SM first-boot storage pilot (contract 1)

Beta approved ROM only. The new `79_smartsafehub_storage` hook runs after the recovery/failsafe hooks and before `80_mount_root`. It does not use a network command, write a bootloader environment, or reinstall kernel/rootfs. The OEM restore contract remains unchanged (265 LEB).

**Safety boundary:** this is an operator-approved experimental ROM, not proof of factory provenance. A deliberate Factory installation of this image must be treated as a data-reset operation. Factory and Sysupgrade share ROM content. Therefore the hook also requires a strict model, layout, mount and positive OEM directory-shape check before deleting anything. The observed OEM paths `/data/etc/econf` and `/data/otf` motivate the fixture; the actual complete OEM directory tree has not yet been verified. Only `etc` and `otf` are allowed at the volume root; only `econf` at `etc`, with nonempty configuration. Unknown files, hidden entries, OpenWrt `upper`/`work`, backup archives, requests, symlinks and other sizes are rejected. No attempt is made to interpret OEM config contents or depend on a firmware version. A specially crafted matching filesystem is not distinguishable by shape alone. Do not enable on Stable or on devices containing unbacked-up data.

- Requires approved ROM marker, exact AX3000SM board, beta firmware metadata, read-only squashfs root and no UBIFS/overlay mount in both namespaces.
- Exact 0/1/3/4 preserved dynamic UBI volumes and optional dynamic ID 2; current volume must be 265 LEB or absent, free >=64 LEB.
- Read-only mount and classify; unmount before any mutation. Recheck the snapshot and mount safety before removal.
- If OEM shape is confirmed, remove only rootfs_data; create ID 2 using actual remaining space. If absent, create only (no deletion). Verify unchanged other volumes and exact allocation. Initialize the newly created UBIFS by RW mount and unmount.
- A failed mount/unmount is not retried. Unsafe unmount stops preinit. Other failures log and leave standard mount_root/factory_pending handling available; do not claim success. A later boot with absent rootfs_data may perform create-only recovery. A normal OpenWrt overlay or fully allocated volume is not deleted.

## Test on spare AX3000SM

1. Back up settings and data, restore verified OEM firmware, confirm setting persistence. Start UART capture.
2. Install approved r12 Beta Factory with Installer. Do not run Sysupgrade.
3. Look for `SmartSafeHub firstboot storage: REMOVE_OEM overlay_lebs=265`, `CREATE overlay_lebs=...`, `READY overlay_lebs=...` before `mount_root`. A SKIP message means the pilot did not modify that volume.
4. Verify identity schema 6, `ubinfo -a`, `df -h /overlay`, and UBIFS max LEB. Expect actual ~76.8 MiB only for previously observed 704-LEB layout; do not hardcode that capacity.
5. If `SKIP_NOT_OEM`, collect names/types only via `ls -la /overlay /overlay/etc /overlay/etc/econf /overlay/otf` after boot (do not upload config contents). The shape must be investigated before broadening the allowlist. Do not retry destructive operations. The existing optional manual Sysupgrade remains an exceptional fallback.
6. Set a password and Wi-Fi name; install a test app or create a test file, reboot, check UUID and data persist. Verify an ordinary Sysupgrade with settings retention and a smaller existing OpenWrt overlay does not trigger deletion.
7. Restore OEM using existing contract 7 protocol and verify persistence, then repeat Factory installation for 15.x and 16.x. Test interruption on a spare device with UART only.

## AX3000Q (1.1.0-r2)

The same hook runs on AX3000Q when its ROM has both `ax3000q-recovery-v1` and `storage-firstboot-v1`. The pipeline adds both markers. Differences from AX3000SM:

- Exactly three dynamic volumes. Accepted ID sets for kernel, rootfs and rootfs_data are 1/2/3 (new device), 1/2/0 (after OEM restoration) and 0/1/2 (after Sysupgrade, and seen after a Factory installation on 2026-12-26). Any other set is `SKIP_LAYOUT`.
- The data volume is recreated under the same ID. If it is absent after a power loss, it is created at ID 3, or 2 when the kernel is ID 0.
- Data and free LEBs must total 767, the only expanded size that the Installer accepts for OEM restoration. Expect `READY overlay_lebs=767` and `available_lebs` 0 in identity schema 6.
- From 1.1.0-r4, the OEM directory names are not checked on AX3000Q. The hook follows the rule of [`mount_root`](https://github.com/openwrt/fstools/blob/master/libfstools/overlay.c), which runs next: unless `.fs_state` is `2` (ready), `mount_root` deletes everything in the volume except `sysupgrade.tgz`. The hook therefore recreates the volume only if `.fs_state` is missing or `1` (pending) and there is no `sysupgrade.tgz`. Otherwise it logs `SKIP_IN_USE`. `SKIP_MOUNT_CHECK` means that the temporary mount could not be verified.
- From 1.1.0-r3, an empty data volume is also expanded. UBIFS cannot mount it read-only, so the hook reads the whole volume and continues only if all 265 LEBs are unwritten (`EMPTY id=...`). Any stored byte or a read error is `SKIP_READONLY_PROBE`. AX3000SM still requires the OEM directories.
- When the hook skips, 265/502 LEB remain and the Installer requires the authenticated Sysupgrade step instead.

From 1.1.0-r3, both models also write these messages to the kernel log. After boot, run `dmesg | grep 'firstboot storage'`. `SKIP_ROM`, `SKIP_MOUNTED` and `SKIP_RECORD` mean that the ROM, mount or firmware record check failed.

On 2026-12-26 a 1.1.0-r2 Beta Factory installation on AX3000Q did not expand and kept 265 LEB. The reason was not recorded. On the same day 1.1.0-r3 logged `SKIP_NOT_OEM`: the volume held a file system from earlier firmware whose files did not match the AX3000SM directory check. `mount_root` then reported that the overlay was not fully initialized and cleared it, so the original file names are unknown. The removal and creation steps have not yet run in the first boot of a real AX3000Q. Confirm the `READY` message on a spare device first.
