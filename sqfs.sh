
echo "===== TERMINAL PACKAGE LIST ====="
grep -nE '^(user-setup|live-config|live-config-systemd)$' \
build/terminal/config/package-lists/*.list.chroot

echo "===== DESKTOP PACKAGE LIST ====="
grep -nE '^(user-setup|live-config|live-config-systemd)$' \
build/desktop/config/package-lists/*.list.chroot
