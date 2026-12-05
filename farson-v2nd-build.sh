
#!/usr/bin/env bash
# Farson Linux Alpha 0.1 - Final repair and build
# Debian 13 Trixie / amd64
#
# Run: bash farson-final-build.sh
# Do NOT run with sudo.
#
# This script preserves existing build caches and does not run
# lb clean --purge. It builds both editions after preflight checks.

set -Eeuo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
LOG="$ROOT/farson-final-build-$(date +%Y%m%d-%H%M%S).log"

exec > >(tee -a "$LOG") 2>&1

info() { echo -e "\n[INFO] $*"; }
error() { echo -e "\n[ERROR] $*" >&2; }
die() { error "$*"; exit 1; }

trap 'error "Failure near line $LINENO. Review: $LOG"' ERR

[[ $EUID -ne 0 ]] || die "Run as normal user, not root."

source /etc/os-release

[[ "$ID" == debian ]] || die "Debian required."
[[ "$VERSION_CODENAME" == trixie ]] || die "Debian 13 Trixie required."
[[ "$(dpkg --print-architecture)" == amd64 ]] || die "amd64 required."

command -v sudo >/dev/null || die "Install sudo first."

sudo -v

info "Farson Linux final build"
info "Project: $ROOT"
info "Log: $LOG"

# --------------------------------------------------
# 1. Verify project structure
# --------------------------------------------------

for edition in terminal desktop; do
    [[ -d "$ROOT/build/$edition" ]] ||
        die "Missing build/$edition directory."

    [[ -d "$ROOT/build/$edition/config/package-lists" ]] ||
        die "Missing package-lists for $edition."
done

# --------------------------------------------------
# 2. Check available disk space
# --------------------------------------------------

FREE_KB=$(df -Pk "$ROOT" | awk 'NR==2 {print $4}')
FREE_GB=$((FREE_KB / 1024 / 1024))

info "Free disk space: ${FREE_GB} GB"

(( FREE_GB >= 12 )) ||
    die "At least 12 GB free space recommended."

# --------------------------------------------------
# 3. Install host build dependencies
# --------------------------------------------------

info "Installing build dependencies."

sudo apt-get update

sudo apt-get install -y \
    live-build \
    debootstrap \
    squashfs-tools \
    xorriso \
    dosfstools \
    mtools \
    isolinux \
    syslinux-common \
    ca-certificates \
    git \
    file \
    curl \
    wget

for cmd in lb mksquashfs unsquashfs xorriso; do
    command -v "$cmd" >/dev/null ||
        die "Missing required command: $cmd"
done

# --------------------------------------------------
# 4. Backup existing configuration
# --------------------------------------------------

BACKUP="$ROOT/backups/final-build-$(date +%Y%m%d-%H%M%S)"

mkdir -p "$BACKUP"

cp -a "$ROOT/build/terminal/config" "$BACKUP/terminal"
cp -a "$ROOT/build/desktop/config" "$BACKUP/desktop"

info "Configuration backup: $BACKUP"

# --------------------------------------------------
# 5. Required live system packages
# --------------------------------------------------

LIVE_PACKAGES=(
    live-boot
    live-boot-initramfs-tools
    live-config
    live-config-systemd
    user-setup
    sudo
    systemd-sysv
)

add_package() {
    local file="$1"
    local package="$2"

    touch "$file"

    if ! grep -qx "$package" "$file"; then
        echo "$package" >> "$file"
        info "Added $package"
    fi
}

# --------------------------------------------------
# 6. Repair Terminal and Desktop configurations
# --------------------------------------------------

configure_edition() {

    local edition="$1"
    local list="$2"
    local base="$ROOT/build/$edition"
    local inc="$base/config/includes.chroot"

    mkdir -p "$inc/etc/live/config.conf.d"

    for package in "${LIVE_PACKAGES[@]}"; do
        add_package "$list" "$package"
    done

    # Live username and hostname.
    cat > "$inc/etc/live/config.conf.d/farson.conf" <<'EOF'
LIVE_USERNAME="farson"
LIVE_HOSTNAME="farson"
LIVE_USER_DEFAULT_GROUPS="audio cdrom dip floppy video plugdev netdev powerdev scanner bluetooth sudo"
EOF

    echo "farson" > "$inc/etc/hostname"

    cat > "$inc/etc/hosts" <<'EOF'
127.0.0.1 localhost
127.0.1.1 farson
::1 localhost ip6-localhost ip6-loopback
EOF

    if [[ "$edition" == desktop ]]; then

        local desktop_list="$base/config/package-lists/farson-desktop.list.chroot"

        for package in \
            xserver-xorg \
            xinit \
            openbox \
            tint2 \
            jgmenu \
            lightdm \
            lightdm-gtk-greeter \
            dbus-x11 \
            pcmanfm \
            feh \
            lxterminal
        do
            add_package "$desktop_list" "$package"
        done

        mkdir -p "$inc/etc/lightdm/lightdm.conf.d"

        cat > "$inc/etc/lightdm/lightdm.conf.d/50-farson.conf" <<'EOF'
[Seat:*]
user-session=openbox
EOF

    fi

    info "Configuring live-build: $edition"

    (
        cd "$base"

        sudo lb config \
            --distribution trixie \
            --architectures amd64 \
            --binary-images iso-hybrid \
            --debian-installer none \
            --archive-areas "main contrib non-free-firmware" \
            --apt-recommends false \
            --bootappend-live "boot=live components username=farson hostname=farson user-default-groups=audio,cdrom,dip,floppy,video,plugdev,netdev,powerdev,scanner,bluetooth,sudo"
    )
}

configure_edition terminal \
    "$ROOT/build/terminal/config/package-lists/farson-core.list.chroot"

configure_edition desktop \
    "$ROOT/build/desktop/config/package-lists/farson-desktop.list.chroot"

# --------------------------------------------------
# 7. Verify Debian repository availability
# --------------------------------------------------

info "Checking package availability."

for package in "${LIVE_PACKAGES[@]}"; do

    candidate=$(apt-cache policy "$package" |
        awk '/Candidate:/ {print $2; exit}')

    [[ -n "$candidate" && "$candidate" != "(none)" ]] ||
        die "No Debian package candidate: $package"

    echo "[OK] $package : $candidate"
done

# --------------------------------------------------
# 8. Build each edition
# --------------------------------------------------

build_edition() {

    local edition="$1"
    local base="$ROOT/build/$edition"

    info "Building Farson $edition"

    (
        cd "$base"

        # Do not purge existing caches.
        # Do not remove an existing working chroot.
        sudo lb build
    )

    info "$edition build completed."
}

if [[ "${SKIP_BUILD:-0}" == "1" ]]; then

    info "SKIP_BUILD enabled: using existing ISO files."

else

    build_edition terminal
    build_edition desktop

fi
# --------------------------------------------------
# 9. Find generated ISOs
# --------------------------------------------------

find_iso() {

    find "$ROOT/build/$1" \
        -maxdepth 2 \
        -type f \
        -name "*.iso" \
        -printf '%T@ %p\n' |
        sort -nr |
        head -n1 |
        cut -d' ' -f2-
}

TERMINAL_ISO="$(find_iso terminal)"
DESKTOP_ISO="$(find_iso desktop)"

[[ -n "$TERMINAL_ISO" ]] ||
    die "Terminal ISO was not generated."

[[ -n "$DESKTOP_ISO" ]] ||
    die "Desktop ISO was not generated."

# --------------------------------------------------
# 10. Validate actual ISO filesystem contents
# --------------------------------------------------


validate_iso() {

    local edition="$1"
    local iso="$2"

    local mount_dir
    local status
    local listing
    local squashfs

    mount_dir=$(mktemp -d)
    status=$(mktemp)
    listing=$(mktemp)

    cleanup_validation() {
        if mountpoint -q "$mount_dir"; then
            sudo umount "$mount_dir" || true
        fi

        rm -rf "$mount_dir"
        rm -f "$status" "$listing"
    }

    info "Inspecting $edition ISO"

    if ! file "$iso"; then
        cleanup_validation
        die "Cannot inspect ISO: $iso"
    fi

    if ! xorriso -indev "$iso" -toc >/dev/null; then
        cleanup_validation
        die "ISO structure invalid: $iso"
    fi

    if ! sudo mount -o loop,ro "$iso" "$mount_dir"; then
        cleanup_validation
        die "Cannot mount $edition ISO"
    fi

    squashfs=$(find "$mount_dir" \
        -type f -name "*.squashfs" -print -quit)

    if [[ -z "$squashfs" ]]; then
        cleanup_validation
        die "SquashFS missing from $edition ISO"
    fi

    # IMPORTANT:
    # Write packages.txt OUTSIDE the read-only ISO mount.
    if ! sudo unsquashfs -cat \
        "$squashfs" \
        var/lib/dpkg/status > "$status"; then

        cleanup_validation
        die "Cannot read package database from $edition ISO"
    fi

    for package in "${LIVE_PACKAGES[@]}"; do

        if ! grep -q "^Package: $package$" "$status"; then
            cleanup_validation
            die "$edition ISO is missing $package"
        fi

        echo "[OK] $edition contains $package"
    done

    # Check live user setup component.
    if ! sudo unsquashfs -ll "$squashfs" > "$listing"; then
        cleanup_validation
        die "Cannot inspect SquashFS files"
    fi

    if ! grep -q 'usr/lib/live/config/0030-user-setup' "$listing"; then
        cleanup_validation
        die "$edition ISO missing user-setup component"
    fi

    if [[ "$edition" == desktop ]]; then

        for package in \
            xserver-xorg openbox tint2 jgmenu lightdm
        do

            if ! grep -q "^Package: $package$" "$status"; then
                cleanup_validation
                die "Desktop ISO missing $package"
            fi

        done

    fi

    cleanup_validation

    info "$edition ISO passed filesystem validation."
}

validate_iso terminal "$TERMINAL_ISO"
validate_iso desktop "$DESKTOP_ISO"

# --------------------------------------------------
# 11. Generate release assets
# --------------------------------------------------

DIST="$ROOT/dist"
mkdir -p "$DIST"

cp "$TERMINAL_ISO" \
    "$DIST/Farson-Linux-Alpha-0.1-Terminal-amd64.iso"

cp "$DESKTOP_ISO" \
    "$DIST/Farson-Linux-Alpha-0.1-Desktop-amd64.iso"

(
    cd "$DIST"

    sha256sum *.iso > SHA256SUMS

    sha256sum -c SHA256SUMS
)

# --------------------------------------------------
# 12. Commit configuration changes
# --------------------------------------------------

if git -C "$ROOT" rev-parse --is-inside-work-tree >/dev/null 2>&1; then

    git -C "$ROOT" add \
        build/terminal/config \
        build/desktop/config

    if ! git -C "$ROOT" diff --cached --quiet; then

        git -C "$ROOT" \
            -c user.name="Farson Linux" \
            -c user.email="farsonyusuf@gmail.com" \
            commit -m "Fix live authentication and boot configuration"

    fi
fi

# --------------------------------------------------
# 13. Final report
# --------------------------------------------------

info "BOTH ISO BUILDS AND CONTENT CHECKS COMPLETED."

ls -lh "$DIST"

echo
echo "SHA256 CHECKSUMS:"
cat "$DIST/SHA256SUMS"

echo
echo "Expected live credentials:"
echo "Username: farson"
echo "Password: live"

echo
echo "Project: $ROOT"
echo "Log: $LOG"

echo
echo "NEXT:"
echo "1. Test both ISOs in VirtualBox."
echo "2. Push the configuration commit."
echo "3. Upload verified ISOs to GitHub Releases."

