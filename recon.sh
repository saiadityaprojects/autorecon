#!/bin/bash

# ============================================================
#  AutoRecon - Automated Website Reconnaissance Tool
#  Created by: Sai Aditya | Anonymous India Internship
#  AI-Assisted Development: Claude (Anthropic)
#  Version: 1.0 | March 2026
# ============================================================

# ── Colours ──────────────────────────────────────────────────
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
CYAN='\033[0;36m'
BOLD='\033[1m'
NC='\033[0m' # No Colour

# ── Banner ───────────────────────────────────────────────────
banner() {
    echo -e "${BLUE}"
    echo "  ╔═══════════════════════════════════════════════════╗"
    echo "  ║          AutoRecon v1.0 - By Sai Aditya           ║"
    echo "  ║     Anonymous India Ethical Hacking Internship    ║"
    echo "  ║   AI-Assisted Tool | Subfinder+Amass+Httprobe     ║"
    echo "  ╚═══════════════════════════════════════════════════╝"
    echo -e "${NC}"
}

# ── Usage ────────────────────────────────────────────────────
usage() {
    echo -e "${YELLOW}Usage:${NC} $0 <domain>"
    echo -e "${YELLOW}Example:${NC} $0 tesla.com"
    exit 1
}

# ── Check tools ──────────────────────────────────────────────
check_tools() {
    echo -e "${CYAN}[*] Checking required tools...${NC}"
    TOOLS=("subfinder" "httprobe" "nmap")
    MISSING=0
    for tool in "${TOOLS[@]}"; do
        if command -v "$tool" &>/dev/null || [ -f "$HOME/go/bin/$tool" ]; then
            echo -e "  ${GREEN}[+]${NC} $tool found"
        else
            echo -e "  ${RED}[-]${NC} $tool NOT found"
            MISSING=1
        fi
    done
    # amass optional
    if command -v amass &>/dev/null || [ -f "$HOME/go/bin/amass" ]; then
        echo -e "  ${GREEN}[+]${NC} amass found"
    else
        echo -e "  ${YELLOW}[!]${NC} amass not found — skipping amass step"
    fi
    if [ $MISSING -eq 1 ]; then
        echo -e "${RED}[!] Some required tools are missing. Install them first.${NC}"
        exit 1
    fi
    echo ""
}

# ── Setup output directory ───────────────────────────────────
setup_dirs() {
    DOMAIN=$1
    TIMESTAMP=$(date +"%Y%m%d_%H%M%S")
    OUTDIR="$HOME/recon_results/${DOMAIN}_${TIMESTAMP}"
    mkdir -p "$OUTDIR"/{subdomains,alive,ports,reports}
    echo -e "${CYAN}[*] Output directory:${NC} $OUTDIR"
    echo ""
}

# ── Step 1: Subfinder ────────────────────────────────────────
run_subfinder() {
    echo -e "${BOLD}${BLUE}━━━ STEP 1: Subfinder — Passive Subdomain Enumeration ━━━${NC}"
    echo -e "${CYAN}[*] Running subfinder on $DOMAIN...${NC}"
    "$HOME/go/bin/subfinder" -d "$DOMAIN" -o "$OUTDIR/subdomains/subfinder.txt" -silent 2>/dev/null
    COUNT=$(wc -l < "$OUTDIR/subdomains/subfinder.txt" 2>/dev/null || echo 0)
    echo -e "${GREEN}[+] Subfinder found: ${BOLD}$COUNT subdomains${NC}"
    echo ""
}

# ── Step 2: Amass ────────────────────────────────────────────
run_amass() {
    if command -v amass &>/dev/null || [ -f "$HOME/go/bin/amass" ]; then
        echo -e "${BOLD}${BLUE}━━━ STEP 2: Amass — Active Subdomain Enumeration ━━━${NC}"
        echo -e "${CYAN}[*] Running amass passive on $DOMAIN (timeout: 3 min)...${NC}"
        timeout 180 "$HOME/go/bin/amass" enum -passive -d "$DOMAIN" \
            -o "$OUTDIR/subdomains/amass.txt" 2>/dev/null
        COUNT=$(wc -l < "$OUTDIR/subdomains/amass.txt" 2>/dev/null || echo 0)
        echo -e "${GREEN}[+] Amass found: ${BOLD}$COUNT subdomains${NC}"
    else
        echo -e "${YELLOW}[!] Skipping Amass (not installed)${NC}"
        touch "$OUTDIR/subdomains/amass.txt"
    fi
    echo ""
}

# ── Step 3: Merge & deduplicate ──────────────────────────────
merge_subdomains() {
    echo -e "${BOLD}${BLUE}━━━ STEP 3: Merging & Deduplicating Results ━━━${NC}"
    cat "$OUTDIR/subdomains/subfinder.txt" \
        "$OUTDIR/subdomains/amass.txt" 2>/dev/null \
        | sort -u > "$OUTDIR/subdomains/all_subdomains.txt"
    TOTAL=$(wc -l < "$OUTDIR/subdomains/all_subdomains.txt")
    echo -e "${GREEN}[+] Total unique subdomains: ${BOLD}$TOTAL${NC}"
    echo ""
}

# ── Step 4: Httprobe — find alive hosts ──────────────────────
run_httprobe() {
    echo -e "${BOLD}${BLUE}━━━ STEP 4: Httprobe — Alive Host Detection ━━━${NC}"
    echo -e "${CYAN}[*] Probing subdomains for HTTP/HTTPS (timeout: 5s)...${NC}"
    cat "$OUTDIR/subdomains/all_subdomains.txt" \
        | "$HOME/go/bin/httprobe" -t 5000 \
        > "$OUTDIR/alive/alive_hosts.txt" 2>/dev/null
    ALIVE=$(wc -l < "$OUTDIR/alive/alive_hosts.txt")
    echo -e "${GREEN}[+] Alive hosts: ${BOLD}$ALIVE${NC}"
    echo -e "${CYAN}[*] Alive hosts:${NC}"
    cat "$OUTDIR/alive/alive_hosts.txt" | head -20
    echo ""
}

# ── Step 5: Nmap port scan ───────────────────────────────────
run_nmap() {
    echo -e "${BOLD}${BLUE}━━━ STEP 5: Nmap — Port Scanning Alive Hosts ━━━${NC}"
    echo -e "${CYAN}[*] Running Nmap on top 100 ports...${NC}"

    # Extract just hostnames from alive hosts
    cat "$OUTDIR/alive/alive_hosts.txt" \
        | sed 's|https\?://||' \
        | sort -u > "$OUTDIR/alive/hostnames.txt"

    nmap -iL "$OUTDIR/alive/hostnames.txt" \
        --top-ports 100 \
        -T4 \
        -oN "$OUTDIR/ports/nmap_results.txt" \
        -oX "$OUTDIR/ports/nmap_results.xml" \
        2>/dev/null

    echo -e "${GREEN}[+] Nmap scan complete — results saved${NC}"
    echo ""
}

# ── Step 6: Generate summary report ─────────────────────────
generate_report() {
    echo -e "${BOLD}${BLUE}━━━ STEP 6: Generating Summary Report ━━━${NC}"
    REPORT="$OUTDIR/reports/summary.txt"
    {
        echo "════════════════════════════════════════════════════"
        echo "  AutoRecon Summary Report"
        echo "  Domain: $DOMAIN"
        echo "  Date:   $(date)"
        echo "  By:     Sai Aditya | Anonymous India Internship"
        echo "════════════════════════════════════════════════════"
        echo ""
        echo "── Subdomain Enumeration ──"
        echo "  Subfinder:        $(wc -l < "$OUTDIR/subdomains/subfinder.txt" 2>/dev/null || echo 0) subdomains"
        echo "  Amass:            $(wc -l < "$OUTDIR/subdomains/amass.txt" 2>/dev/null || echo 0) subdomains"
        echo "  Total Unique:     $(wc -l < "$OUTDIR/subdomains/all_subdomains.txt" 2>/dev/null || echo 0) subdomains"
        echo ""
        echo "── Alive Hosts ──"
        echo "  HTTP/HTTPS alive: $(wc -l < "$OUTDIR/alive/alive_hosts.txt" 2>/dev/null || echo 0) hosts"
        echo ""
        echo "── All Subdomains ──"
        cat "$OUTDIR/subdomains/all_subdomains.txt" 2>/dev/null
        echo ""
        echo "── Alive Hosts ──"
        cat "$OUTDIR/alive/alive_hosts.txt" 2>/dev/null
        echo ""
        echo "── Nmap Results ──"
        grep -A2 "open" "$OUTDIR/ports/nmap_results.txt" 2>/dev/null | head -50
    } > "$REPORT"

    echo -e "${GREEN}[+] Report saved to: $REPORT${NC}"
    echo ""
}

# ── Final summary ────────────────────────────────────────────
final_summary() {
    echo -e "${BOLD}${GREEN}"
    echo "  ╔═══════════════════════════════════════════╗"
    echo "  ║         AutoRecon Scan Complete!          ║"
    echo "  ╚═══════════════════════════════════════════╝"
    echo -e "${NC}"
    echo -e "  ${CYAN}Target:${NC}      $DOMAIN"
    echo -e "  ${CYAN}Results in:${NC}  $OUTDIR"
    echo -e "  ${CYAN}Subdomains:${NC}  $(wc -l < "$OUTDIR/subdomains/all_subdomains.txt" 2>/dev/null || echo 0)"
    echo -e "  ${CYAN}Alive hosts:${NC} $(wc -l < "$OUTDIR/alive/alive_hosts.txt" 2>/dev/null || echo 0)"
    echo ""
    echo -e "  ${YELLOW}Output structure:${NC}"
    echo "  $OUTDIR/"
    echo "  ├── subdomains/  (subfinder.txt, amass.txt, all_subdomains.txt)"
    echo "  ├── alive/       (alive_hosts.txt, hostnames.txt)"
    echo "  ├── ports/       (nmap_results.txt, nmap_results.xml)"
    echo "  └── reports/     (summary.txt)"
    echo ""
}

# ── Main ─────────────────────────────────────────────────────
main() {
    banner
    [ -z "$1" ] && usage
    DOMAIN=$1
    check_tools
    setup_dirs "$DOMAIN"
    run_subfinder
    run_amass
    merge_subdomains
    run_httprobe
    run_nmap
    generate_report
    final_summary
}

main "$@"
