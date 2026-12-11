
#!/usr/bin/env bash
set -Eeuo pipefail

cd ~/farson/build/terminal

CHROOT="$PWD/chroot"

if [[ ! -f "$CHROOT/var/lib/dpkg/status" ]]; then
    echo "[ERROR] Existing build chroot is invalid."
    exit 1
fi

cleanup() {
    echo "[INFO] Cleaning temporary mounts..."
    sudo umount "$CHROOT/etc/resolv.conf" 2>/dev/null || true
    sudo umount -R "$CHROOT/sys" 2>/dev/null || true
    sudo umount -R "$CHROOT/proc" 2>/dev/null || true
    sudo umount -R "$CHROOT/dev" 2>/dev/null || true
}

trap cleanup EXIT

echo "[INFO] Mounting required system files..."

sudo mount --rbind /dev "$CHROOT/dev"
sudo mount --make-rslave "$CHROOT/dev"

sudo mount --rbind /proc "$CHROOT/proc"
sudo mount --make-rslave "$CHROOT/proc"

sudo mount --rbind /sys "$CHROOT/sys"
sudo mount --make-rslave "$CHROOT/sys"

sudo mount --bind /etc/resolv.conf "$CHROOT/etc/resolv.conf"

echo "[INFO] Updating package indexes inside chroot..."

sudo chroot "$CHROOT" apt-get update

echo "[INFO] Installing user-setup..."

sudo chroot "$CHROOT" apt-get install -y user-setup

echo "[INFO] Verifying installation..."

sudo chroot "$CHROOT" dpkg-query -W \
    -f='${Package} ${Status} ${Version}\n' user-setup

echo
echo "[SUCCESS] user-setup installation verified."
