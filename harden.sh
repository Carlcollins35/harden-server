#!/usr/bin/env bash
set -euo pipefail

LOGFILE="/var/log/ubuntu24-hardening.log"
exec > >(tee -a "$LOGFILE") 2>&1

if [[ $EUID -ne 0 ]]; then
  echo "Run this script as root."
  exit 1
fi

echo "[1/7] Updating system..."
apt update
apt upgrade -y

echo "[2/7] Installing security packages..."
apt install -y ufw fail2ban unattended-upgrades apt-listchanges

echo "[3/7] Configuring UFW..."
ufw default deny incoming
ufw default allow outgoing
ufw allow OpenSSH
ufw --force enable

echo "[4/7] Configuring Fail2Ban..."
cat >/etc/fail2ban/jail.local <<'EOF'
[DEFAULT]
bantime = 1h
findtime = 10m
maxretry = 5
backend = systemd

[sshd]
enabled = true
port = ssh
mode = aggressive
EOF

systemctl enable fail2ban
systemctl restart fail2ban

echo "[5/7] Enabling unattended upgrades..."
dpkg-reconfigure -f noninteractive unattended-upgrades
cat >/etc/apt/apt.conf.d/20auto-upgrades <<'EOF'
APT::Periodic::Update-Package-Lists "1";
APT::Periodic::Unattended-Upgrade "1";
EOF

echo "[6/7] Hardening SSH..."
SSH_CONFIG="/etc/ssh/sshd_config"

cp "$SSH_CONFIG" "${SSH_CONFIG}.bak.$(date +%F-%H%M%S)"

grep -q '^PermitRootLogin' "$SSH_CONFIG" && sed -i 's/^PermitRootLogin.*/PermitRootLogin no/' "$SSH_CONFIG" || echo 'PermitRootLogin no' >> "$SSH_CONFIG"
grep -q '^PasswordAuthentication' "$SSH_CONFIG" && sed -i 's/^PasswordAuthentication.*/PasswordAuthentication no/' "$SSH_CONFIG" || echo 'PasswordAuthentication no' >> "$SSH_CONFIG"
grep -q '^X11Forwarding' "$SSH_CONFIG" && sed -i 's/^X11Forwarding.*/X11Forwarding no/' "$SSH_CONFIG" || echo 'X11Forwarding no' >> "$SSH_CONFIG"

systemctl restart ssh

echo "[7/7] Enabling AppArmor..."
apt install -y apparmor apparmor-utils
systemctl enable apparmor
systemctl start apparmor

echo "Hardening complete."
echo "Review firewall rules: ufw status verbose"
echo "Review Fail2Ban: fail2ban-client status sshd"
