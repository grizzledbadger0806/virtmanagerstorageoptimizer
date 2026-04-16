# VM Backup, Clean & Compress

A bash utility for KVM/libvirt environments that backs up, cleans, and compacts all `qcow2` virtual machine disks in one pass. Intended for lab and homelab use where disk bloat from snapshots and sparse allocation builds up over time.

---

## What It Does

For every VM registered in libvirt, the script:

1. **Skips non-halted VMs** — only processes VMs in a `shut off` state, warning and skipping anything else
2. **Detects the primary disk** — uses `virsh domblklist` to find the first attached `.qcow2` disk without any XML parsing
3. **Purges all snapshots** — deletes all internal snapshots via `virsh snapshot-delete` and removes leftover XML files from `/var/lib/libvirt/qemu/snapshot/<VM>/`
4. **Creates a golden backup** — copies the raw disk image to a configurable backup directory as `GOLDEN_<VM>.qcow2`
5. **Compacts the disk** — converts the disk in-place with `qemu-img convert` using `preallocation=off` to reclaim sparse/unused space, verifies the result with `qemu-img check`, then atomically swaps it back

---

## Requirements

- Linux host with KVM/libvirt installed
- `virsh` and `qemu-img` in `$PATH`
- Bash 4+
- Sufficient free disk space on the backup destination for a full copy of each VM disk
- All VMs must be **shut off** before running — the script will not force-stop them

---

## Configuration

Before running, edit the one variable at the top of the script:

```bash
GOLDEN_DIR="INSERT_PATH_HERE_FOR_GOLDEN_BACKUPS"
```

Set this to the full path where golden backup images should be stored, e.g.:

```bash
GOLDEN_DIR="/mnt/nas/vm-backups/golden"
```

The directory will be created automatically if it does not exist.

---

## Usage

```bash
# Make executable (first time only)
chmod +x VM_Bup_Clean_Compress_Prod.sh

# Run as root or a user with libvirt access
sudo ./VM_Bup_Clean_Compress_Prod.sh
```

The script connects to `qemu:///system` — run as `root` or as a user in the `libvirt` group.

---

## Output

For each VM the script prints a progress block to stdout:

```
==================================
Processing VM: win10-lab
==================================
VM is shut off, proceeding with cleanup and compression...

Detected disk: /var/lib/libvirt/images/win10-lab.qcow2

Cleaning snapshots...
  Deleting snapshot: snap1

Backing up /var/lib/libvirt/images/win10-lab.qcow2 to /mnt/nas/vm-backups/golden/GOLDEN_win10-lab.qcow2
Backup complete: /mnt/nas/vm-backups/golden/GOLDEN_win10-lab.qcow2

Converting and compacting...
Verifying...
Swapping...
DONE: win10-lab

==================================
Completed VM: win10-lab
==================================
```

---

## Notes & Warnings

> **⚠️ Shut off all VMs before running.** Writing to a live disk image will corrupt it. The script checks state and skips running VMs, but verify beforehand.

- **Snapshot errors are non-fatal.** If `virsh snapshot-delete` fails (e.g. a broken snapshot chain), the script continues. The subsequent `qemu-img convert` step will typically flatten leftover snapshot data anyway.
- **Only the first `qcow2` disk is processed.** VMs with multiple attached disks will have only their primary disk backed up and compacted — secondary disks are untouched.
- **The golden backup is a raw pre-compaction copy.** It reflects the full pre-cleanup disk size, so factor this into your available space estimate.
- **In-place compaction uses a temp file.** The original disk is not replaced until `qemu-img check` passes on the converted copy, so a failed conversion will not destroy the source image.
- The script uses `set -euo pipefail` — any unexpected error halts execution immediately. Already-completed VMs earlier in the loop are unaffected.
