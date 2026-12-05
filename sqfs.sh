cd ~/farson || exit 1

echo "===== FARSON ISO DIAGNOSTICS ====="

echo "[1] Searching for Terminal ISO..."

find "$PWD/build/terminal" -type f -name "*.iso" -ls

ISO=$(find "$PWD/build/terminal" -type f -name "*.iso" -print -quit)

if [ -z "$ISO" ]; then
    echo "[ERROR] No Terminal ISO found!"
    exit 1
fi

echo "[OK] ISO: $ISO"

echo
echo "[2] Checking ISO file..."

file "$ISO"
ls -lh "$ISO"

echo
echo "[3] Checking ISO contents..."

xorriso -indev "$ISO" -find / -name '*.squashfs' -print

echo
echo "[4] Mounting ISO..."

TMP=$(mktemp -d)

if ! sudo mount -o loop,ro "$ISO" "$TMP"; then
    echo "[ERROR] ISO mounting failed."
    rmdir "$TMP"
    exit 1
fi

echo "[OK] Mounted at: $TMP"

echo
echo "[5] Listing ISO contents..."

sudo find "$TMP" -maxdepth 3 -type f | head -40

echo
echo "[6] Searching for SquashFS..."

SQFS=$(sudo find "$TMP" -type f -name "*.squashfs" -print -quit)

if [ -z "$SQFS" ]; then
    echo "[ERROR] No SquashFS found inside ISO."
    sudo umount "$TMP"
    rmdir "$TMP"
    exit 1
fi

echo "[OK] SquashFS found: $SQFS"

echo
echo "[7] Checking user-setup component..."

sudo unsquashfs -ll "$SQFS" | grep -i 'user-setup' || true

echo
echo "[8] Checking installed packages..."

sudo unsquashfs -cat "$SQFS" var/lib/dpkg/status |
grep -A8 -E '^Package: (live-config|user-setup)$' || true

echo
echo "===== DIAGNOSTICS COMPLETED ====="

sudo umount "$TMP"
rmdir "$TMP"
