#!/bin/bash

set -euo pipefail

export LIBVIRT_DEFAULT_URI="qemu:///system"

GOLDEN_DIR="INSERT_PATH_HERE_FOR_GOLDEN_BACKUPS"
mkdir -p "$GOLDEN_DIR"

echo "=================================="
echo "VirtManager VM Disk Cleaner and Optimizer"
echo "=================================="
echo ""
echo "!!!NOTICE!!! If a snapshot clean up creates an error, the compression and compacting will more than likely clean it up."
echo "!!!NOTICE!!! Just ignore any errors here and continue with the process."
echo "!!!NOTICE!!! If you want to remove the snapshots manually you can do so with the following command: virsh snapshot-delete <VM_NAME> --snapshotname <SNAPSHOT_NAME>"
echo ""
for VM in $(virsh list --all --name); do
    [[ -z "$VM" ]] && continue

    echo "=================================="
    echo "Processing VM: $VM"
    echo "=================================="
    # Confirm VM is shut off
    STATE=$(virsh domstate "$VM")
    if [[ "$STATE" != "shut off" ]]; then
        echo "WARNING: $VM is not shut off (state: $STATE), skipping"
        continue
    fi
    echo "VM is shut off, proceeding with cleanup and compression..."
    echo ""
    # =========================================================
    # SAFE DISK DETECTION — uses domblklist, no XML parsing
    # =========================================================
    DISK=$(virsh domblklist "$VM" --details | awk '$2=="disk" && $4 ~ /\.qcow2$/ {print $4}' | head -n 1)
    echo "Detected disk: $DISK"
    echo ""
    # =========================================================
    # SNAPSHOT CLEANUP
    # =========================================================
    echo "Cleaning snapshots..."
    SNAPS=$(virsh snapshot-list "$VM" --name 2>/dev/null || true)
    for SNAP in $SNAPS; do
        [[ -z "$SNAP" ]] && continue
        echo "  Deleting snapshot: $SNAP"
        virsh snapshot-delete "$VM" --snapshotname "$SNAP" || true
    done
    SNAPSHOT_DIR="/var/lib/libvirt/qemu/snapshot/$VM"
    if [[ -d "$SNAPSHOT_DIR" ]]; then
        rm -f "$SNAPSHOT_DIR"/*.xml 2>/dev/null || true
        rmdir "$SNAPSHOT_DIR" 2>/dev/null || true
    fi
    echo ""
    echo "Snapshot cleanup complete for $VM"
    echo ""
    # =========================================================
    # GOLDEN BACKUP
    # =========================================================
    BACKUP="$GOLDEN_DIR/GOLDEN_${VM}.qcow2"
    echo "Backing up $DISK to $BACKUP"
    rsync -ah --progress $DISK $BACKUP
    echo "Backup complete: $BACKUP"
    echo ""
    # =========================================================
    # COMPACT DISK
    # =========================================================
    TMP="${DISK}.tmp.$$"
    echo "Converting and compacting..."
    qemu-img convert -O qcow2 -o preallocation=off $DISK $TMP
    echo "Verifying..."
    qemu-img check $TMP
    echo "Swapping..."
    mv -f $TMP $DISK
    echo "DONE: $VM"
    echo ""
    echo "=================================="
    echo "Completed VM: $VM"
    echo "=================================="
done

echo "VirtManager Space Cleanup and Compression Complete for all VMs"