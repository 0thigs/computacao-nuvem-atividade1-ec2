#!/usr/bin/env bash
# =============================================================================
# coletar-evidencias.sh - Coleta as evidencias tecnicas do laboratorio.
# Gera: evidencias/evidencias-<data>.md  (colar no relatorio)
#
#   export AWS_PROFILE=academy
#   ./coletar-evidencias.sh [INSTANCE_ID]
# =============================================================================
set -uo pipefail

DIR="$(cd "$(dirname "$0")" && pwd)"
REGIAO="${AWS_REGION:-us-east-1}"
KEY_FILE="${KEY_FILE:-$HOME/.ssh/atividade1-ec2-key.pem}"
export AWS_DEFAULT_REGION="$REGIAO" AWS_PAGER=""

INSTANCE_ID="${1:-$(cat "$DIR/.instance-id" 2>/dev/null || true)}"
[[ -n "$INSTANCE_ID" ]] || { echo "Uso: $0 <instance-id>"; exit 1; }

mkdir -p "$DIR/evidencias"
OUT="$DIR/evidencias/evidencias-$(date +%Y%m%d-%H%M).md"

sec()  { printf '\n## %s\n\n' "$*" >> "$OUT"; }
code() { printf '```\n' >> "$OUT"; cat >> "$OUT"; printf '```\n' >> "$OUT"; }
run()  { printf '\n**Comando:** `%s`\n\n' "$*" >> "$OUT"; { eval "$@" 2>&1 || true; } | code; }

IP=$(aws ec2 describe-instances --instance-ids "$INSTANCE_ID" \
      --query 'Reservations[0].Instances[0].PublicIpAddress' --output text)

{
  echo "# Evidencias tecnicas - Atividade 1 (EC2)"
  echo
  echo "- **Coletado em:** $(date '+%d/%m/%Y %H:%M:%S %Z')"
  echo "- **Instance ID:** \`$INSTANCE_ID\`"
  echo "- **Regiao:** \`$REGIAO\`"
  echo "- **IP publico:** \`$IP\`"
} > "$OUT"

# ---------------------------------------------------------------- lado AWS ---
sec "1. Estado e configuracao da instancia (plano de controle AWS)"
run "aws ec2 describe-instances --instance-ids $INSTANCE_ID \
  --query 'Reservations[0].Instances[0].{InstanceId:InstanceId,Estado:State.Name,Tipo:InstanceType,AMI:ImageId,AZ:Placement.AvailabilityZone,IPPublico:PublicIpAddress,IPPrivado:PrivateIpAddress,DNS:PublicDnsName,KeyPair:KeyName,IMDSv2:MetadataOptions.HttpTokens,Monitoramento:Monitoring.State,Lancada:LaunchTime}' \
  --output table"

sec "2. Tags aplicadas (governanca e rastreabilidade)"
run "aws ec2 describe-instances --instance-ids $INSTANCE_ID \
  --query 'Reservations[0].Instances[0].Tags' --output table"

sec "3. Status checks da AWS (system + instance)"
run "aws ec2 describe-instance-status --instance-ids $INSTANCE_ID \
  --query 'InstanceStatuses[0].{SystemStatus:SystemStatus.Status,InstanceStatus:InstanceStatus.Status}' \
  --output table"

sec "4. Volume EBS - criptografia em repouso"
VOL=$(aws ec2 describe-instances --instance-ids "$INSTANCE_ID" \
        --query 'Reservations[0].Instances[0].BlockDeviceMappings[0].Ebs.VolumeId' --output text)
run "aws ec2 describe-volumes --volume-ids $VOL \
  --query 'Volumes[0].{VolumeId:VolumeId,TamanhoGiB:Size,Tipo:VolumeType,Criptografado:Encrypted,KMSKey:KmsKeyId,Estado:State}' \
  --output table"

sec "5. Security Group - regras de entrada (menor privilegio)"
SG=$(aws ec2 describe-instances --instance-ids "$INSTANCE_ID" \
       --query 'Reservations[0].Instances[0].SecurityGroups[0].GroupId' --output text)
run "aws ec2 describe-security-groups --group-ids $SG \
  --query 'SecurityGroups[0].IpPermissions[].{Protocolo:IpProtocol,De:FromPort,Ate:ToPort,Origem:IpRanges[0].CidrIp,Descricao:IpRanges[0].Description}' \
  --output table"

# ------------------------------------------------------- acesso externo HTTP --
sec "6. Prova de acesso externo (HTTP a partir da Internet)"
run "curl -sS -i --max-time 20 http://$IP | head -20"

# ------------------------------------------------------------- lado sistema ---
if [[ -f "$KEY_FILE" ]]; then
  SSH=(ssh -i "$KEY_FILE" -o StrictHostKeyChecking=accept-new -o ConnectTimeout=15 "ubuntu@$IP")
  sec "7. Sistema operacional e recursos"
  run "\"\${SSH[@]}\" 'hostnamectl; echo; uptime; echo; free -h; echo; df -h /'"

  sec "8. Servico web ativo e habilitado no boot"
  run "\"\${SSH[@]}\" 'systemctl is-enabled nginx; systemctl --no-pager --lines=0 status nginx'"

  sec "9. Firewall de host (UFW)"
  run "\"\${SSH[@]}\" 'sudo ufw status verbose'"

  sec "10. Protecao contra brute force (fail2ban)"
  run "\"\${SSH[@]}\" 'sudo fail2ban-client status sshd'"

  sec "11. Hardening do SSH (configuracao efetiva)"
  run "\"\${SSH[@]}\" 'sudo sshd -T | grep -E \"^(permitrootlogin|passwordauthentication|maxauthtries|x11forwarding|permitemptypasswords)\"'"

  sec "12. Atualizacoes de seguranca automaticas"
  run "\"\${SSH[@]}\" 'systemctl is-active unattended-upgrades; cat /etc/apt/apt.conf.d/20auto-upgrades'"

  sec "13. Pacotes pendentes de atualizacao (esperado: nenhum)"
  run "\"\${SSH[@]}\" 'sudo apt-get update -qq >/dev/null 2>&1; apt list --upgradable 2>/dev/null'"

  sec "14. Log do provisionamento automatizado (cloud-init / user-data)"
  run "\"\${SSH[@]}\" 'sudo tail -25 /var/log/user-data.log'"
else
  sec "7-14. Coleta via SSH"
  echo "> Chave privada nao encontrada em \`$KEY_FILE\`. Defina KEY_FILE=... e rode de novo." >> "$OUT"
fi

echo
echo "Evidencias salvas em: $OUT"
