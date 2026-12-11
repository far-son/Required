cd ~/farson

ISO=$(find "$PWD/build/terminal" \
    -type f -name "*.iso" -print -quit)

TMP=$(mktemp -d)

sudo mount -o loop,ro "$ISO" "$TMP" || exit 1

SQFS=$(sudo find "$TMP" \
    -type f -name "*.squashfs" -print -quit)

echo "Checking user-setup in Terminal ISO..."

sudo unsquashfs -cat "$SQFS" var/lib/dpkg/status |
awk '
/^Package: (user-setup|live-config|live-config-systemd)$/ {
    print_package=1
}
print_package {print}
/^$/ {print_package=0}
'

sudo umount "$TMP"
rmdir "$TMP"
