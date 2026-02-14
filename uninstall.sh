#!/bin/bash

# TorGate Uninstallation Script
# For Debian-based systems only

TORGATE_DIR="/etc/torgate"
INSTALL_BIN="/usr/local/bin/torgate"
STATUS_FILE="$TORGATE_DIR/torgate.status"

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

log_warning() {
    echo -e "${ORANGE}[!] $1${NC}"
}

# ============================================
# Checks
# ============================================
check_root() {
    if [[ $EUID -ne 0 ]]; then
        log_error "This script must be run as root"
        echo "    Usage: sudo ./uninstall.sh"
        exit 1
    fi
}

is_running() {
    if [[ -f "$STATUS_FILE" ]] && grep -q "running" "$STATUS_FILE" 2>/dev/null; then
        return 0
    fi
    return 1
}

# ============================================
# Stop TorGate if Running
# ============================================
stop_torgate() {
    if is_running; then
        log_warning "TorGate is currently running"
        log_info "Stopping TorGate before uninstall..."
        
        if [[ -x "$INSTALL_BIN" ]]; then
            "$INSTALL_BIN" stop
        else
            log_info "Manually stopping Tor and restoring settings..."
            
            if [[ -f "$TORGATE_DIR/tor.pid" ]]; then
                kill $(cat "$TORGATE_DIR/tor.pid") 2>/dev/null
            fi
            killall tor 2>/dev/null
            
            if [[ -f "$TORGATE_DIR/backup/iptables.rules.backup" ]]; then
                iptables-restore < "$TORGATE_DIR/backup/iptables.rules.backup"
            else
                iptables -F
                iptables -t nat -F
                iptables -P INPUT ACCEPT
                iptables -P FORWARD ACCEPT
                iptables -P OUTPUT ACCEPT
            fi
            
            if [[ -f "$TORGATE_DIR/backup/ip6tables.rules.backup" ]]; then
                ip6tables-restore < "$TORGATE_DIR/backup/ip6tables.rules.backup"
            else
                ip6tables -F
                ip6tables -t nat -F
                ip6tables -P INPUT ACCEPT
                ip6tables -P FORWARD ACCEPT
                ip6tables -P OUTPUT ACCEPT
            fi
            
            sysctl -w net.ipv6.conf.all.disable_ipv6=0 > /dev/null 2>&1
            sysctl -w net.ipv6.conf.default.disable_ipv6=0 > /dev/null 2>&1
            
            chattr -i /etc/resolv.conf 2>/dev/null
            if [[ -f "$TORGATE_DIR/backup/resolv.conf.backup" ]]; then
                cp "$TORGATE_DIR/backup/resolv.conf.backup" /etc/resolv.conf
            fi
            
            if [[ -f "$TORGATE_DIR/backup/torrc.backup" ]]; then
                cp "$TORGATE_DIR/backup/torrc.backup" /etc/tor/torrc
            fi
            
            if [[ -f "$TORGATE_DIR/backup/mac_addresses.backup" ]]; then
                while IFS=: read -r iface mac; do
                    if [[ -n "$iface" ]] && [[ -n "$mac" ]]; then
                        ip link set "$iface" down 2>/dev/null
                        ip link set "$iface" address "$mac" 2>/dev/null
                        ip link set "$iface" up 2>/dev/null
                    fi
                done < "$TORGATE_DIR/backup/mac_addresses.backup"
            fi
        fi
        
        log_success "TorGate stopped"
    fi
}

# ============================================
# Uninstallation
# ============================================
remove_binary() {
    log_info "Removing TorGate binary..."
    if [[ -f "$INSTALL_BIN" ]]; then
        rm -f "$INSTALL_BIN"
        log_success "Binary removed: $INSTALL_BIN"
    else
        log_info "Binary not found, skipping"
    fi
}

remove_config_dir() {
    log_info "Removing configuration directory..."
    if [[ -d "$TORGATE_DIR" ]]; then
        rm -rf "$TORGATE_DIR"
        log_success "Configuration directory removed: $TORGATE_DIR"
    else
        log_info "Configuration directory not found, skipping"
    fi
}

enable_systemd_tor() {
    log_info "Re-enabling systemd Tor service..."
    systemctl enable tor 2>/dev/null
    log_success "Systemd Tor service re-enabled"
    log_info "You can start Tor with: sudo systemctl start tor"
}

# ============================================
# Main
# ============================================
main() {
    show_banner
    
    check_root
    
    log_info "Starting TorGate uninstallation..."
    echo ""
    
    stop_torgate
    echo ""
    
    remove_binary
    echo ""
    
    remove_config_dir
    echo ""
    
    enable_systemd_tor
    echo ""
    
    log_success "============================================"
    log_success "TorGate has been completely uninstalled"
    log_success "============================================"
    echo ""
    log_info "Note: The following packages were NOT removed:"
    echo "    - tor"
    echo "    - obfs4proxy"
    echo "    - snowflake-client"
    echo ""
    log_info "To remove them manually, run:"
    echo "    sudo apt remove tor obfs4proxy snowflake-client"
    echo ""
}

main "$@"

