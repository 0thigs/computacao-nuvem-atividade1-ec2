#!/bin/bash
# =============================================================================
# user-data.sh - Provisionamento automatizado da instancia EC2 (Ubuntu 26.04)
# Executado pelo cloud-init no PRIMEIRO BOOT, como root.
# Log completo: /var/log/user-data.log
# =============================================================================
set -euxo pipefail
exec > >(tee /var/log/user-data.log | logger -t user-data -s 2>/dev/console) 2>&1

export DEBIAN_FRONTEND=noninteractive

# --- 1. Identidade da maquina ------------------------------------------------
hostnamectl set-hostname web-atividade01
timedatectl set-timezone America/Sao_Paulo

# --- 2. Atualizacao completa do SO (boa pratica pos-instalacao #1) -----------
apt-get update -y
apt-get -y -o Dpkg::Options::="--force-confdef" -o Dpkg::Options::="--force-confold" upgrade

# --- 3. Pacotes base ---------------------------------------------------------
apt-get install -y \
  nginx ufw fail2ban unattended-upgrades \
  chrony curl jq unzip htop ca-certificates

# --- 4. Firewall de host (defesa em profundidade, alem do Security Group) ----
ufw default deny incoming
ufw default allow outgoing
ufw allow OpenSSH
ufw allow 'Nginx HTTP'
ufw --force enable

# --- 5. Hardening do SSH -----------------------------------------------------
cat > /etc/ssh/sshd_config.d/99-hardening.conf <<'EOF'
PermitRootLogin no
PasswordAuthentication no
KbdInteractiveAuthentication no
PermitEmptyPasswords no
X11Forwarding no
MaxAuthTries 3
LoginGraceTime 30
ClientAliveInterval 300
ClientAliveCountMax 2
EOF
sshd -t
systemctl restart ssh

# --- 6. Atualizacoes de seguranca automaticas --------------------------------
cat > /etc/apt/apt.conf.d/20auto-upgrades <<'EOF'
APT::Periodic::Update-Package-Lists "1";
APT::Periodic::Unattended-Upgrade "1";
APT::Periodic::AutocleanInterval "7";
EOF
systemctl enable --now unattended-upgrades

# --- 7. Protecao contra brute force ------------------------------------------
cat > /etc/fail2ban/jail.local <<'EOF'
[sshd]
enabled  = true
port     = ssh
backend  = systemd
maxretry = 4
findtime = 10m
bantime  = 1h
EOF
systemctl enable --now fail2ban

# --- 8. Hardening basico do Nginx --------------------------------------------
# ATENCAO: o nginx.conf do Ubuntu ja define "server_tokens". Redeclarar em conf.d
# provoca "directive is duplicate" e faz o "nginx -t" falhar. Altera-se a diretiva
# existente em vez de criar uma nova.
sed -i 's/server_tokens .*/server_tokens off;/' /etc/nginx/nginx.conf

cat > /etc/nginx/conf.d/hardening.conf <<'EOF'
add_header X-Frame-Options        "SAMEORIGIN" always;
add_header X-Content-Type-Options "nosniff"    always;
add_header Referrer-Policy        "no-referrer-when-downgrade" always;
EOF

# --- 9. Pagina de evidencia (regenerada a cada boot) -------------------------
cat > /usr/local/bin/gerar-evidencia.sh <<'EOF'
#!/bin/bash
set -euo pipefail

# IMDSv2: e obrigatorio obter um token antes de consultar o metadata service.
TOKEN=$(curl -sS -X PUT "http://169.254.169.254/latest/api/token" \
        -H "X-aws-ec2-metadata-token-ttl-seconds: 300")
imds() { curl -sS -H "X-aws-ec2-metadata-token: $TOKEN" \
         "http://169.254.169.254/latest/meta-data/$1"; }

IID=$(imds instance-id)
ITYPE=$(imds instance-type)
AZ=$(imds placement/availability-zone)
REGION=$(imds placement/region)
IPPUB=$(imds public-ipv4 || echo "n/d")
IPPRIV=$(imds local-ipv4)
AMI=$(imds ami-id)

HOSTN=$(hostname)
OSNAME=$(. /etc/os-release && echo "$PRETTY_NAME")
KERNEL=$(uname -r)
NGXV=$(nginx -v 2>&1 | sed 's|nginx version: ||')
AGORA=$(date '+%d/%m/%Y %H:%M:%S %Z')

cat > /var/www/html/index.html <<HTML
<!doctype html>
<html lang="pt-BR">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Atividade 1 - EC2 em operacao</title>
<style>
  body { font-family: system-ui, -apple-system, "Segoe UI", sans-serif;
         margin: 0; padding: 2.5rem 1.25rem; background: #0f1720; color: #e6edf3; }
  main { max-width: 720px; margin: 0 auto; }
  .badge { display:inline-block; background:#1f6f43; color:#d8f5e4; padding:.3rem .7rem;
           border-radius:999px; font-size:.75rem; letter-spacing:.06em; text-transform:uppercase; }
  h1 { font-size: 1.7rem; margin:.8rem 0 .2rem; }
  p.sub { color:#9fb0c0; margin-top:0; }
  table { width:100%; border-collapse:collapse; margin-top:1.5rem;
          background:#151f2a; border-radius:10px; overflow:hidden; }
  td { padding:.7rem .9rem; border-bottom:1px solid #22303d; font-size:.92rem; }
  td:first-child { color:#9fb0c0; width:42%; }
  td:last-child { font-family: ui-monospace, Consolas, monospace; }
  tr:last-child td { border-bottom:none; }
  footer { margin-top:1.6rem; color:#7d8fa1; font-size:.8rem; line-height:1.5; }
</style>
</head>
<body>
<main>
  <span class="badge">Servidor ativo</span>
  <h1>Atividade 1 &mdash; Criacao de EC2</h1>
  <p class="sub">Instancia Amazon EC2 provisionada, endurecida e servindo trafego HTTP publico.</p>
  <table>
    <tr><td>Hostname</td><td>$HOSTN</td></tr>
    <tr><td>Instance ID</td><td>$IID</td></tr>
    <tr><td>Tipo de instancia</td><td>$ITYPE</td></tr>
    <tr><td>Regiao / AZ</td><td>$REGION / $AZ</td></tr>
    <tr><td>IP publico</td><td>$IPPUB</td></tr>
    <tr><td>IP privado</td><td>$IPPRIV</td></tr>
    <tr><td>AMI</td><td>$AMI</td></tr>
    <tr><td>Sistema operacional</td><td>$OSNAME</td></tr>
    <tr><td>Kernel</td><td>$KERNEL</td></tr>
    <tr><td>Servidor web</td><td>$NGXV</td></tr>
    <tr><td>Pagina gerada em</td><td>$AGORA</td></tr>
  </table>
  <footer>Provisionamento automatizado via cloud-init (user-data).
  IMDSv2 obrigatorio &middot; volume EBS criptografado &middot; UFW + fail2ban ativos &middot;
  atualizacoes de seguranca automaticas.</footer>
</main>
</body>
</html>
HTML
EOF
chmod +x /usr/local/bin/gerar-evidencia.sh

# O IP publico muda ao parar/iniciar a instancia: regenera a pagina a cada boot.
cat > /etc/systemd/system/gerar-evidencia.service <<'EOF'
[Unit]
Description=Gera a pagina de evidencia da Atividade 1
After=network-online.target nginx.service
Wants=network-online.target

[Service]
Type=oneshot
ExecStart=/usr/local/bin/gerar-evidencia.sh

[Install]
WantedBy=multi-user.target
EOF
systemctl daemon-reload
systemctl enable gerar-evidencia.service

/usr/local/bin/gerar-evidencia.sh
nginx -t
systemctl enable --now nginx
systemctl reload nginx

echo "=== PROVISIONAMENTO CONCLUIDO EM $(date) ==="
