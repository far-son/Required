
cd ~/farson/build/terminal || exit 1

echo "===== 1. PACKAGE LIST ====="
grep -n '^user-setup$' config/package-lists/*.list.chroot

echo
echo "===== 2. BUILD CHROOT PACKAGE STATUS ====="

if sudo grep -q '^Package: user-setup$' chroot/var/lib/dpkg/status; then
    echo "[FOUND] user-setup is installed in the build chroot"
    sudo grep -A8 '^Package: user-setup$' chroot/var/lib/dpkg/status
else
    echo "[MISSING] user-setup is NOT installed in the build chroot"
fi

echo
echo "===== 3. HOST PACKAGE AVAILABILITY ====="
apt-cache policy user-setup

echo
echo "===== 4. BUILD LOG REFERENCES ====="
sudo grep -i 'user-setup' build.log 2>/dev/null | tail -30 || true

echo
echo "===== 5. BUILD DIRECTORY ====="
ls -ld chroot config/package-lists
