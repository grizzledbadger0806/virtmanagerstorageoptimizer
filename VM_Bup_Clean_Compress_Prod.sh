#!/bin/bash

set -euo pipefail

export LIBVIRT_DEFAULT_URI="qemu:///system"

GOLDEN_DIR="INSERT_PATH_HERE_FOR_GOLDEN_BACKUPS"
mkdir -p "$GOLDEN_DIR"

# Step 1: Use an array to handle VM names safely
mapfile -t VMS < <(virsh list --all --name)

for VM in "${VMS[@]}"; do
    [[ -z "$VM" ]] && continue

    echo "=================================="
    echo "Processing VM: $VM"
    echo "=================================="

    STATE=$(virsh domstate "$VM")
    if [[ "$STATE" != "shut off" ]]; then
        echo "WARNING: $VM is not shut off (state: $STATE), skipping"
        continue
    fi

    # Step 2: Safer disk detection using a while loop
    DISK=""
    while read -r type device target source; do
        if [[ "$type" == "disk" && "$source" == *.qcow2 ]]; then
            DISK="$source"
            break
        fi
    done < <(virsh domblklist "$VM" --details --inactive | tail -n +3)

    if [[ -z "$DISK" ]]; then
        echo "No qcow2 disk detected for $VM, skipping..."
        continue
    fi

    echo "Detected disk: $DISK"
    echo ""

    # Snapshot Cleanup
    echo "Cleaning snapshots..."
    mapfile -t SNAPS < <(virsh snapshot-list "$VM" --name 2>/dev/null || true)
    for SNAP in "${SNAPS[@]}"; do
        [[ -z "$SNAP" ]] && continue
        echo "  Deleting snapshot: $SNAP"
        virsh snapshot-delete "$VM" --snapshotname "$SNAP" || true
    done

    SNAPSHOT_DIR="/var/lib/libvirt/qemu/snapshot/$VM"
    if [[ -d "$SNAPSHOT_DIR" ]]; then
        rm -f "$SNAPSHOT_DIR"/*.xml 2>/dev/null || true
        rmdir "$SNAPSHOT_DIR" 2>/dev/null || true
    fi

    # Golden Backup
    BACKUP="$GOLDEN_DIR/GOLDEN_${VM}.qcow2"
    echo "Backing up $DISK to $BACKUP"
    cp -f "$DISK" "$BACKUP"
    
    # Compact Disk
    TMP="${DISK}.tmp.$$"
    echo "Converting and compacting..."
    qemu-img convert -O qcow2 -o preallocation=off "$DISK" "$TMP"
    qemu-img check "$TMP"
    mv -f "$TMP" "$DISK"

    echo "Completed VM: $VM"
    echo "=================================="
done

echo "VirtManager Space Cleanup and Compression Complete for all VMs"
