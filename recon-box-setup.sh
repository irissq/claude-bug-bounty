#!/usr/bin/env bash
#
# recon-box-setup.sh
# Fresh Ubuntu 22.04/24.04 DigitalOcean droplet -> loaded bug bounty recon box.
#
# READ THIS WHOLE FILE BEFORE RUNNING IT. You're a developer; never paste a
# setup script from the internet into a root shell without reading it first.
# That habit is literally what the access-control skill teaches you to exploit.
#
# Run as a normal sudo user (NOT root). If you only have root, the script will
# create a 'hunter' user and tell you to re-run as them.
#
# Usage:
#   chmod +x recon-box-setup.sh
#   ./recon-box-setup.sh
#
set -euo pipefail

# ---------------------------------------------------------------------------
# 0. Safety: refuse to run as root, create a working user instead
# ---------------------------------------------------------------------------
if [[ "${EUID}" -eq 0 ]]; then
  echo "[!] Running as root. Creating a non-root 'hunter' user instead."
  if ! id hunter &>/dev/null; then
    adduser --disabled-password --gecos "" hunter
    usermod -aG sudo hunter
    # passwordless sudo for convenience on a single-user box; remove if you prefer prompts
    echo "hunter ALL=(ALL) NOPASSWD:ALL" > /etc/sudoers.d/hunter
    # copy your SSH key so you can log in as hunter
    if [[ -f /root/.ssh/authorized_keys ]]; then
      mkdir -p /home/hunter/.ssh
      cp /root/.ssh/authorized_keys /home/hunter/.ssh/
      chown -R hunter:hunter /home/hunter/.ssh
      chmod 700 /home/hunter/.ssh
      chmod 600 /home/hunter/.ssh/authorized_keys
    fi
  fi
  echo "[+] Done. Now log in as 'hunter' and re-run this script:"
  echo "    ssh hunter@<your-droplet-ip>"
  echo "    ./recon-box-setup.sh"
  exit 0
fi

echo "[*] Running as $(whoami). Starting setup..."

# ---------------------------------------------------------------------------
# 1. System packages
# ---------------------------------------------------------------------------
echo "[*] Updating system and installing base packages..."
sudo apt-get update -y
sudo apt-get upgrade -y
sudo apt-get install -y \
  git curl wget jq unzip zip build-essential \
  tmux vim nano htop \
  python3 python3-pip python3-venv pipx \
  nmap dnsutils whois \
  ca-certificates

# ---------------------------------------------------------------------------
# 2. Basic firewall (allow SSH, deny the rest inbound)
# ---------------------------------------------------------------------------
echo "[*] Configuring UFW firewall (SSH allowed, rest denied inbound)..."
sudo apt-get install -y ufw
sudo ufw allow OpenSSH
sudo ufw --force enable

# ---------------------------------------------------------------------------
# 3. Go (latest stable, fetched dynamically so this never goes stale)
# ---------------------------------------------------------------------------
echo "[*] Installing latest stable Go..."
GO_LATEST="$(curl -s https://go.dev/VERSION?m=text | head -n1)"
ARCH="$(dpkg --print-architecture)"   # amd64 or arm64
GO_TARBALL="${GO_LATEST}.linux-${ARCH}.tar.gz"
cd /tmp
wget -q "https://go.dev/dl/${GO_TARBALL}"
sudo rm -rf /usr/local/go
sudo tar -C /usr/local -xzf "${GO_TARBALL}"
rm -f "${GO_TARBALL}"

# Wire Go into PATH for this and future shells
if ! grep -q "/usr/local/go/bin" "${HOME}/.bashrc"; then
  {
    echo ''
    echo '# Go'
    echo 'export PATH=$PATH:/usr/local/go/bin:$HOME/go/bin'
    echo 'export GOPATH=$HOME/go'
  } >> "${HOME}/.bashrc"
fi
export PATH="$PATH:/usr/local/go/bin:$HOME/go/bin"
export GOPATH="$HOME/go"
echo "[+] $(/usr/local/go/bin/go version)"

# ---------------------------------------------------------------------------
# 4. ProjectDiscovery suite + friends (the actual recon engine)
# ---------------------------------------------------------------------------
echo "[*] Installing recon tools via go install (this takes a few minutes)..."

go_install() {
  echo "    -> $1"
  go install "$1" 2>/dev/null || echo "    [!] failed: $1 (continuing)"
}

# ProjectDiscovery core
go_install github.com/projectdiscovery/subfinder/v2/cmd/subfinder@latest
go_install github.com/projectdiscovery/httpx/cmd/httpx@latest
go_install github.com/projectdiscovery/nuclei/v3/cmd/nuclei@latest
go_install github.com/projectdiscovery/katana/cmd/katana@latest
go_install github.com/projectdiscovery/dnsx/cmd/dnsx@latest
go_install github.com/projectdiscovery/naabu/v2/cmd/naabu@latest
go_install github.com/projectdiscovery/notify/cmd/notify@latest

# tomnomnom + community staples
go_install github.com/tomnomnom/assetfinder@latest
go_install github.com/tomnomnom/gf@latest
go_install github.com/tomnomnom/waybackurls@latest
go_install github.com/lc/gau/v2/cmd/gau@latest
go_install github.com/ffuf/ffuf/v2@latest
go_install github.com/hahwul/dalfox/v2@latest

# naabu needs libpcap for some scan modes
sudo apt-get install -y libpcap-dev

# ---------------------------------------------------------------------------
# 5. nuclei templates
# ---------------------------------------------------------------------------
echo "[*] Updating nuclei templates..."
"$HOME/go/bin/nuclei" -update-templates 2>/dev/null || echo "[!] run 'nuclei -update-templates' manually later"

# ---------------------------------------------------------------------------
# 6. gf patterns (grep helpers for triaging recon output)
# ---------------------------------------------------------------------------
echo "[*] Installing gf patterns..."
mkdir -p "$HOME/.gf"
if [[ ! -d /tmp/gf-patterns ]]; then
  git clone -q https://github.com/tomnomnom/gf /tmp/gf-src 2>/dev/null || true
  cp /tmp/gf-src/examples/*.json "$HOME/.gf/" 2>/dev/null || true
  git clone -q https://github.com/1ndianl33t/Gf-Patterns /tmp/gf-patterns 2>/dev/null || true
  cp /tmp/gf-patterns/*.json "$HOME/.gf/" 2>/dev/null || true
fi

# ---------------------------------------------------------------------------
# 7. SecLists wordlists (curated, the standard reference set)
# ---------------------------------------------------------------------------
echo "[*] Cloning SecLists (large, ~1GB)... skip with Ctrl-C if you don't want it"
if [[ ! -d "$HOME/wordlists/SecLists" ]]; then
  mkdir -p "$HOME/wordlists"
  git clone -q --depth 1 https://github.com/danielmiessler/SecLists "$HOME/wordlists/SecLists" \
    || echo "[!] SecLists clone failed, grab it manually later"
fi

# ---------------------------------------------------------------------------
# 8. Workspace layout
# ---------------------------------------------------------------------------
echo "[*] Creating workspace..."
mkdir -p "$HOME/recon" "$HOME/tools" "$HOME/loot"

# ---------------------------------------------------------------------------
# Done
# ---------------------------------------------------------------------------
cat <<'EOF'

============================================================
  Recon box ready.
============================================================
  Run this to load Go into your current shell:
      source ~/.bashrc

  Verify tools:
      subfinder -version
      httpx -version
      nuclei -version

  Optional API keys for better coverage (edit the config files):
      subfinder: ~/.config/subfinder/provider-config.yaml
      Chaos:     export CHAOS_KEY="..."   (in ~/.bashrc)

  Always run long scans inside tmux so they survive disconnects:
      tmux new -s recon
      # ...launch your scan...
      # detach: Ctrl-b then d   |   reattach: tmux attach -t recon

  REMINDER: in-scope targets only. A VPS makes you faster at
  following the rules or breaking them. Follow them.
============================================================
EOF
