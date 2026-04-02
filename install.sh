#!/bin/bash
# =============================================================================
# SMI USB Display Driver - Easy Installer for Arch Linux / CachyOS
#
# Usage:
#   sudo bash install.sh                          # auto-detect .run in current dir
#   sudo bash install.sh SMIUSBDisplay-driver.*.run
#   sudo bash install.sh --uninstall
#
# https://github.com/GrupoPegazus/smi-usbdisplay-archlinux
# =============================================================================
set -euo pipefail

readonly COREDIR=/opt/siliconmotion
readonly LOGPATH=/var/log/SMIUSBDisplay
readonly PRODUCT="SMI USB Display Driver"

# ─── Colors ──────────────────────────────────────────────────────────────────
RED='\033[0;31m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'
CYAN='\033[0;36m'; BOLD='\033[1m'; NC='\033[0m'

log_ok()   { echo -e "  ${GREEN}✓${NC} $1"; }
log_warn() { echo -e "  ${YELLOW}⚠${NC} $1"; }
log_err()  { echo -e "  ${RED}✗${NC} $1" >&2; }
log_step() { echo -e "\n${CYAN}[$1/$TOTAL]${NC} ${BOLD}$2${NC}"; }
die()      { log_err "$1"; exit 1; }

banner() {
    echo ""
    echo -e "${BOLD}══════════════════════════════════════════════${NC}"
    echo -e "${BOLD} $1${NC}"
    echo -e "${BOLD}══════════════════════════════════════════════${NC}"
    echo ""
}

# ─── Root check ──────────────────────────────────────────────────────────────
[ "$(id -u)" != "0" ] && die "Run as root: sudo bash $0 $*"

# ─── Uninstall ───────────────────────────────────────────────────────────────
do_uninstall() {
    banner "$PRODUCT - Uninstaller"

    echo "Stopping service..."
    systemctl stop smiusbdisplay.service 2>/dev/null || true
    systemctl disable smiusbdisplay.service 2>/dev/null || true

    echo "Removing files..."
    rm -rf "$COREDIR"
    rm -rf "$LOGPATH"
    rm -f /etc/udev/rules.d/99-smiusbdisplay.rules
    rm -f /usr/lib/systemd/system/smiusbdisplay.service
    rm -f /usr/share/X11/xorg.conf.d/20-smi.conf
    rm -f /usr/lib/libevdi.so.0 /usr/lib/libevdi.so.1
    rm -f /usr/bin/SMIFWLogCapture /usr/bin/smi-installer

    # Keep evdi config if evdi-dkms is still installed
    if ! pacman -Qs evdi-dkms &>/dev/null 2>&1; then
        rm -f /etc/modprobe.d/evdi.conf /etc/modules-load.d/evdi.conf
    fi

    systemctl daemon-reload
    udevadm control --reload-rules 2>/dev/null || true
    udevadm trigger 2>/dev/null || true

    echo ""
    log_ok "Uninstall complete! Please reboot to finish."
    exit 0
}

# ─── Parse args ──────────────────────────────────────────────────────────────
RUN_FILE=""

while [ $# -gt 0 ]; do
    case "$1" in
        --uninstall|-u) do_uninstall ;;
        --help|-h)
            echo "Usage:"
            echo "  sudo bash $0                             Auto-detect .run file"
            echo "  sudo bash $0 SMIUSBDisplay-driver.*.run  Specify .run file"
            echo "  sudo bash $0 --uninstall                 Uninstall the driver"
            exit 0 ;;
        *.run) RUN_FILE="$1" ;;
        *) die "Unknown argument: $1  (use --help)" ;;
    esac
    shift
done

# ─── Find .run file ─────────────────────────────────────────────────────────
if [ -z "$RUN_FILE" ]; then
    for dir in "." "$HOME/Downloads" "$(pwd)"; do
        found=$(find "$dir" -maxdepth 2 -name "SMIUSBDisplay-driver*.run" -type f 2>/dev/null | head -1)
        [ -n "$found" ] && RUN_FILE="$found" && break
    done
fi

[ -z "$RUN_FILE" ] && die ".run file not found!
  Download from: https://www.siliconmotion.com/downloads/
  Then either place it in this directory or pass it as argument:
  sudo bash $0 /path/to/SMIUSBDisplay-driver.*.run"

[ ! -f "$RUN_FILE" ] && die "File not found: $RUN_FILE"

banner "$PRODUCT - Installer"
echo "  .run file: $RUN_FILE"

# ─── Extract .run ────────────────────────────────────────────────────────────
TOTAL=8
log_step 1 "Extracting driver from .run..."

EXTRACT_DIR=$(mktemp -d)
trap "rm -rf '$EXTRACT_DIR'" EXIT

if ! bash "$RUN_FILE" --noexec --target "$EXTRACT_DIR" 2>/dev/null; then
    die "Failed to extract $RUN_FILE"
fi

log_ok "Extracted to temporary directory"

# Detect binary locations (structure varies between driver versions)
find_in_extract() {
    local name="$1"
    local result=""
    # Direct match
    result=$(find "$EXTRACT_DIR" -name "$name" -type f 2>/dev/null | head -1)
    [ -n "$result" ] && echo "$result" && return

    # x64-ubuntu_ prefix (flat extraction)
    local prefixed
    case "$name" in
        SMIUSBDisplayManager) prefixed="x64-ubuntu_SMIUSBDisplayManager" ;;
        SMIFWLogCapture)      prefixed="x64-ubuntu_SMIFWLogCapture" ;;
        libusb-1.0.so.0.2.0) prefixed="x64-ubuntu_libusb-1_0_so_0_2.0" ;;
        evdi.tar.gz)          prefixed="evdi_tar.gz" ;;
        *) prefixed="" ;;
    esac
    [ -n "$prefixed" ] && result=$(find "$EXTRACT_DIR" -name "$prefixed" -type f 2>/dev/null | head -1)
    [ -n "$result" ] && echo "$result" && return

    # Inside x64-ubuntu/ subfolder
    result=$(find "$EXTRACT_DIR" -path "*/x64-ubuntu/$name" -type f 2>/dev/null | head -1)
    [ -n "$result" ] && echo "$result" && return

    echo ""
}

# Verify main binary exists
SMI_BIN=$(find_in_extract "SMIUSBDisplayManager")
[ -z "$SMI_BIN" ] && die "SMIUSBDisplayManager not found inside .run"

# ─── Check dependencies ─────────────────────────────────────────────────────
log_step 2 "Checking dependencies..."

MISSING=0
INSTALL_PKGS=""

for cmd in dkms modprobe make gcc; do
    if ! command -v "$cmd" &>/dev/null; then
        log_err "Command not found: $cmd"
        MISSING=1
    fi
done

if ! pacman -Qs libdrm &>/dev/null 2>&1; then
    log_err "Missing: libdrm"
    INSTALL_PKGS="$INSTALL_PKGS libdrm"
    MISSING=1
fi

if ! pacman -Qs pkgconf &>/dev/null 2>&1 && ! command -v pkg-config &>/dev/null; then
    log_err "Missing: pkgconf"
    INSTALL_PKGS="$INSTALL_PKGS pkgconf"
    MISSING=1
fi

KVER=$(uname -r)
if [ ! -d "/lib/modules/$KVER/build" ]; then
    log_err "Missing: kernel headers for $KVER"
    echo ""
    echo "  Install the correct headers for your kernel. Examples:"
    echo "    CachyOS:  sudo pacman -S linux-cachyos-headers"
    echo "    Arch:     sudo pacman -S linux-headers"
    echo "    LTS:      sudo pacman -S linux-lts-headers"
    echo ""
    MISSING=1
fi

# Check if evdi is installed (via pacman or DKMS)
EVDI_INSTALLED=0
if dkms status 2>/dev/null | grep -q "evdi.*installed"; then
    EVDI_INSTALLED=1
fi

if [ "$EVDI_INSTALLED" == "0" ]; then
    log_warn "EVDI (evdi-dkms) not found."
    echo ""
    echo "  EVDI is required. Install it with:"
    echo "    paru -S evdi-dkms"
    echo "    # or: yay -S evdi-dkms"
    echo ""
    read -rp "  Try installing EVDI from the SMI package instead? [y/N] " CHOICE
    if [[ "${CHOICE:-N}" =~ ^[Yy]$ ]]; then
        EVDI_FROM_SMI=1
    else
        MISSING=1
    fi
else
    EVDI_FROM_SMI=0
    log_ok "EVDI already installed via DKMS"
fi

if [ -n "$INSTALL_PKGS" ]; then
    echo ""
    echo "  Try: sudo pacman -S $INSTALL_PKGS"
fi

[ "$MISSING" == "1" ] && die "Install the missing dependencies above and try again."

log_ok "All dependencies satisfied (kernel $KVER)"

# ─── Install core files ─────────────────────────────────────────────────────
log_step 3 "Installing files to $COREDIR..."

mkdir -p "$COREDIR" "$LOGPATH"
chmod 0755 "$COREDIR"

# SMIUSBDisplayManager
cp -f "$SMI_BIN" "$COREDIR/SMIUSBDisplayManager"
chmod 0755 "$COREDIR/SMIUSBDisplayManager"
log_ok "SMIUSBDisplayManager"

# SMIFWLogCapture
SRC=$(find_in_extract "SMIFWLogCapture")
if [ -n "$SRC" ]; then
    cp -f "$SRC" "$COREDIR/SMIFWLogCapture"
    chmod 0755 "$COREDIR/SMIFWLogCapture"
    ln -sf "$COREDIR/SMIFWLogCapture" /usr/bin/SMIFWLogCapture
    log_ok "SMIFWLogCapture"
fi

# Bundled libusb (does NOT overwrite system lib)
SRC=$(find_in_extract "libusb-1.0.so.0.2.0")
if [ -n "$SRC" ]; then
    cp -f "$SRC" "$COREDIR/libusb-1.0.so.0.2.0"
    chmod 0755 "$COREDIR/libusb-1.0.so.0.2.0"
    ln -sf "$COREDIR/libusb-1.0.so.0.2.0" "$COREDIR/libusb-1.0.so.0"
    ln -sf "$COREDIR/libusb-1.0.so.0.2.0" "$COREDIR/libusb-1.0.so"
    log_ok "libusb (bundled, system lib untouched)"
fi

# ─── Firmware ────────────────────────────────────────────────────────────────
log_step 4 "Installing firmware..."

for fw in Bootloader0.bin Bootloader1.bin firmware0.bin USBDisplay.bin; do
    SRC=$(find_in_extract "$fw")
    if [ -n "$SRC" ]; then
        cp -f "$SRC" "$COREDIR/"
        log_ok "$fw"
    else
        log_warn "$fw not found (may not be needed for your hardware)"
    fi
done

# ─── EVDI ────────────────────────────────────────────────────────────────────
log_step 5 "Setting up EVDI..."

EVDI_TARGZ=$(find_in_extract "evdi.tar.gz")
if [ -n "$EVDI_TARGZ" ]; then
    EVDI_TMP=$(mktemp -d)
    tar xf "$EVDI_TARGZ" -C "$EVDI_TMP"

    # Build libevdi
    echo "  Building libevdi..."
    (
        cd "$EVDI_TMP/library"
        if make -j"$(nproc)" 2>&1 | tail -3; then
            cp -f libevdi.so "$COREDIR/"
            chmod 0755 "$COREDIR/libevdi.so"
            ln -sf "$COREDIR/libevdi.so" /usr/lib/libevdi.so.0
            ln -sf "$COREDIR/libevdi.so" /usr/lib/libevdi.so.1
            log_ok "libevdi built and installed"
        else
            log_warn "Failed to build libevdi — using system version"
        fi
    ) || true

    # Backup source for future rebuilds
    cp -f "$EVDI_TARGZ" "$COREDIR/evdi.tar.gz"

    # Install DKMS module from SMI package if needed
    if [ "${EVDI_FROM_SMI:-0}" == "1" ]; then
        echo "  Installing EVDI DKMS module..."
        (dkms install "$EVDI_TMP/module" 2>&1 | tail -5) || log_warn "DKMS install failed"
    fi

    rm -rf "$EVDI_TMP"
else
    log_warn "evdi.tar.gz not found — using system evdi"
fi

# Module configuration
printf 'evdi\n' > /etc/modules-load.d/evdi.conf
printf 'options evdi initial_device_count=4\n' > /etc/modprobe.d/evdi.conf
log_ok "EVDI module configured (initial_device_count=4)"

# ─── udev + systemd ─────────────────────────────────────────────────────────
log_step 6 "Setting up udev rules and systemd service..."

# udev handler
cat > "$COREDIR/smi-udev.sh" <<'UDEVEOF'
#!/bin/sh
get_smi_count() { cat /sys/bus/usb/devices/*/manufacturer 2>/dev/null | grep -c "Silicon_Motion"; }
start_svc() { systemctl start smiusbdisplay 2>/dev/null; }
stop_svc()  { systemctl stop smiusbdisplay 2>/dev/null; }

symlink_dir() { echo "$1/siliconmotion/by-id"; }

case "$1" in
    add)
        mkdir -p "$(symlink_dir "$2")"
        ln -sf "$4" "$(symlink_dir "$2")/$3"
        [ "$(get_smi_count)" != "0" ] && start_svc
        ;;
    remove)
        dir="$(symlink_dir "$2")"
        for f in "$dir"/*; do
            [ ! -e "$f" ] && unlink "$f" 2>/dev/null
        done
        (cd "$2" && rmdir -p --ignore-fail-on-non-empty siliconmotion/by-id 2>/dev/null)
        count=0
        [ -d "$dir" ] && count=$(find "$dir" -type l -exec test -e {} \; -print 2>/dev/null | wc -l)
        [ "$count" = "0" ] && stop_svc
        ;;
    START)
        [ "$(get_smi_count)" != "0" ] && start_svc
        ;;
esac
UDEVEOF
chmod 0755 "$COREDIR/smi-udev.sh"

# udev rules
cat > /etc/udev/rules.d/99-smiusbdisplay.rules <<'RULESEOF'
ACTION=="add", SUBSYSTEM=="usb", DRIVERS=="usb", \
 ATTR{idVendor}=="090c", IMPORT{builtin}="usb_id", \
 ATTR{bDeviceClass}=="ef", \
 ENV{SMIUSBDISPLAY_DEVNAME}="$env{DEVNAME}", \
 ENV{SMIUSBDISPLAY_DEVICE_ID}="$env{ID_BUS}-$env{BUSNUM}-$env{DEVNUM}-$env{ID_SERIAL}", \
 RUN+="/opt/siliconmotion/smi-udev.sh add $root $env{SMIUSBDISPLAY_DEVICE_ID} $env{SMIUSBDISPLAY_DEVNAME}"

ACTION=="remove", ATTR{bDeviceClass}=="ef", \
 ENV{PRODUCT}=="90c/*", \
 RUN+="/opt/siliconmotion/smi-udev.sh remove $root $env{DEVNAME}"
RULESEOF
chmod 0644 /etc/udev/rules.d/99-smiusbdisplay.rules

# systemd service
cat > /usr/lib/systemd/system/smiusbdisplay.service <<'SVCEOF'
[Unit]
Description=SiliconMotion USB Display Driver Service
After=display-manager.service

[Service]
ExecStartPre=/sbin/modprobe evdi
ExecStart=/opt/siliconmotion/SMIUSBDisplayManager
Restart=always
WorkingDirectory=/opt/siliconmotion
RestartSec=5
Environment=LD_LIBRARY_PATH=/opt/siliconmotion

[Install]
WantedBy=graphical.target
SVCEOF
chmod 0644 /usr/lib/systemd/system/smiusbdisplay.service

systemctl daemon-reload
systemctl enable smiusbdisplay.service
log_ok "smiusbdisplay service enabled"

# ─── Xorg config ────────────────────────────────────────────────────────────
log_step 7 "Xorg configuration (for X11 sessions)..."

mkdir -p /usr/share/X11/xorg.conf.d
cat > /usr/share/X11/xorg.conf.d/20-smi.conf <<'XORGEOF'
Section "Device"
    Identifier "SiliconMotion"
    Driver "modesetting"
    Option "PageFlip" "false"
EndSection
XORGEOF
chmod 644 /usr/share/X11/xorg.conf.d/20-smi.conf
log_ok "Xorg configured"

# ─── Reload udev ────────────────────────────────────────────────────────────
log_step 8 "Finalizing..."

udevadm control --reload-rules 2>/dev/null || true
udevadm trigger 2>/dev/null || true
log_ok "udev rules reloaded"

# ─── Done ────────────────────────────────────────────────────────────────────
echo ""
echo -e "${GREEN}══════════════════════════════════════════════${NC}"
echo -e "${GREEN} ✓ Installation complete!${NC}"
echo -e "${GREEN}══════════════════════════════════════════════${NC}"
echo ""
echo "  Next steps:"
echo "    1. sudo reboot"
echo "    2. Connect your USB display adapter"
echo "    3. systemctl status smiusbdisplay.service"
echo ""
echo "  To uninstall:  sudo bash $0 --uninstall"
echo ""
