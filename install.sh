#!/bin/bash

# TorGate Installation Script
# Supports Debian-based and Arch-based systems

TORGATE_DIR="/etc/torgate"
INSTALL_BIN="/usr/local/bin/torgate"

# ============================================
# Banner
# ============================================
show_banner() {
    cat << 'EOF'

╔═══════════════════════════════════════════════╗
║                    TorGate                    ║
║           Anonymous Traffic Gateway           ║
╚═══════════════════════════════════════════════╝

EOF
}

# Colors
WHITE='\033[1;37m'
GREEN='\033[0;32m'
RED='\033[0;31m'
ORANGE='\033[0;33m'
NC='\033[0m'

log_info() {
    echo -e "${WHITE}[*] $1${NC}"
}

log_success() {
    echo -e "${GREEN}[+] $1${NC}"
}

log_error() {
    echo -e "${RED}[-] $1${NC}"
}

# ============================================
# Checks
# ============================================
check_root() {
    if [[ $EUID -ne 0 ]]; then
        log_error "This script must be run as root"
        echo "    Usage: sudo ./install.sh"
        exit 1
    fi
}

detect_distro() {
    if [[ -r /etc/os-release ]]; then
        # shellcheck disable=SC1091
        . /etc/os-release
    else
        log_error "Cannot detect distro (missing /etc/os-release)"
        exit 1
    fi

    case "$ID" in
        debian|ubuntu|linuxmint|pop)
            DISTRO_FAMILY="debian"
            PKG_MGR="apt"
            ;;
        arch|manjaro|endeavouros|garuda)
            DISTRO_FAMILY="arch"
            PKG_MGR="pacman"
            ;;
        *)
            log_error "Unsupported distro: $ID"
            exit 1
            ;;
    esac
}

have_cmd() { command -v "$1" &>/dev/null; }

run_as_sudo_user() {
    if [[ -z "${SUDO_USER:-}" || "$SUDO_USER" == "root" ]]; then
        log_error "AUR installs require a non-root user."
        echo "Run using: sudo ./install.sh"
        exit 1
    fi
    sudo -u "$SUDO_USER" -H bash -lc "$*"
}

# ============================================
# Dependency Installation
# ============================================

install_dependencies_debian() {
    log_info "Updating package lists..."
    apt update -qq

    log_info "Installing dependencies (only missing ones)..."

    if ! have_cmd tor; then
        log_info "Installing tor..."
        apt install -y tor
    else
        log_info "tor is already installed"
    fi

    if ! have_cmd obfs4proxy; then
        log_info "Installing obfs4proxy..."
        apt install -y obfs4proxy
    else
        log_info "obfs4proxy is already installed"
    fi

    if ! have_cmd snowflake-client; then
        log_info "Installing snowflake-client..."
        apt install -y snowflake-client
    else
        log_info "snowflake-client is already installed"
    fi

    if ! have_cmd curl; then
        log_info "Installing curl..."
        apt install -y curl
    else
        log_info "curl is already installed"
    fi

    log_success "Dependencies installed (Debian-family)"
}

install_dependencies_arch() {
    log_info "Updating package lists..."
    pacman -Sy --noconfirm

    log_info "Installing official repo dependencies..."
    pacman -S --needed --noconfirm tor curl

    # Check if already installed
    if have_cmd obfs4proxy && (have_cmd snowflake-client || have_cmd snowflake-pt-client); then
        log_success "All dependencies already installed"
        return
    fi

    # Install via AUR helper
    if have_cmd yay; then
        log_info "Installing AUR dependencies via yay..."
        run_as_sudo_user "yay -S --needed --noconfirm obfs4proxy snowflake-pt-client-bin || yay -S --needed --noconfirm obfs4proxy snowflake-pt-client"
        log_success "AUR dependencies installed"
    else
        log_error "Missing AUR helper (yay)."
        echo ""
        echo "On Arch you must install manually:"
        echo "  - obfs4proxy"
        echo "  - snowflake-pt-client or snowflake-pt-client-bin"
        echo ""
        echo "Then re-run this installer."
        exit 1
    fi
}

install_dependencies() {
    case "$PKG_MGR" in
        apt) install_dependencies_debian ;;
        pacman) install_dependencies_arch ;;
        *)
            log_error "Unsupported package manager: $PKG_MGR"
            exit 1
            ;;
    esac
}

# ============================================
# File Installation
# ============================================

create_config_dir() {
    log_info "Creating configuration directory..."
    mkdir -p "$TORGATE_DIR"
    mkdir -p "$TORGATE_DIR/backup"
    log_success "Configuration directory created: $TORGATE_DIR"
}

install_binary() {
    log_info "Installing TorGate binary..."

    SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

    if [[ -f "$SCRIPT_DIR/torgate" ]]; then
        cp "$SCRIPT_DIR/torgate" "$INSTALL_BIN"
        chmod +x "$INSTALL_BIN"
        log_success "TorGate binary installed to $INSTALL_BIN"
    else
        log_error "torgate binary not found in $SCRIPT_DIR"
        exit 1
    fi
}

install_help() {
    log_info "Installing help documentation..."

    SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

    if [[ -f "$SCRIPT_DIR/help.txt" ]]; then
        cp "$SCRIPT_DIR/help.txt" "$TORGATE_DIR/help.txt"
        log_success "Help documentation installed"
    else
        log_info "help.txt not found, skipping"
    fi
}

install_config() {
    log_info "Installing configuration file..."

    if [[ -f "$TORGATE_DIR/torgate.conf" ]]; then
        log_info "Configuration file already exists, skipping"
        return
    fi

    SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

    if [[ -f "$SCRIPT_DIR/torgate.conf" ]]; then
        cp "$SCRIPT_DIR/torgate.conf" "$TORGATE_DIR/torgate.conf"
        chmod 666 "$TORGATE_DIR/torgate.conf"
        log_success "Configuration file installed: $TORGATE_DIR/torgate.conf"
    else
        log_error "torgate.conf not found in $SCRIPT_DIR"
        exit 1
    fi
}

disable_systemd_tor() {
    log_info "Disabling systemd Tor service (TorGate manages Tor itself)..."
    systemctl stop tor 2>/dev/null
    systemctl disable tor 2>/dev/null
    log_success "Systemd Tor service disabled"
}

# ============================================
# Main
# ============================================
main() {
    show_banner

    check_root
    detect_distro

    log_info "Detected distro family: $DISTRO_FAMILY"
    echo ""

    log_info "Starting TorGate installation..."
    echo ""

    install_dependencies
    echo ""

    create_config_dir
    echo ""

    install_binary
    echo ""

    install_help
    echo ""

    install_config
    echo ""

    disable_systemd_tor
    echo ""

    log_success "============================================"
    log_success "TorGate installation complete!"
    log_success "============================================"
    echo ""
    log_info "Configuration file: $TORGATE_DIR/torgate.conf"
    log_info "Add your bridges to the configuration file before using bridge options."
    echo ""
    log_info "Usage:"
    echo "    sudo torgate start           # Direct connection"
    echo "    sudo torgate start -o        # Use obfs4 bridge"
    echo "    sudo torgate start -s        # Use snowflake bridge"
    echo "    sudo torgate start -m        # Use meek_lite bridge"
    echo "    sudo torgate stop            # Stop and restore"
    echo "    sudo torgate help            # Show help"
    echo ""
}

main "$@"
