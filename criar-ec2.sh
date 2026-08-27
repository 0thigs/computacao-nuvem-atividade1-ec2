#!/usr/bin/env bash
# =============================================================================
# criar-ec2.sh - Provisiona a instancia da Atividade 1 via AWS CLI.
# Ambiente alvo: AWS Academy Learner Lab (credenciais temporarias, us-east-1).
#
#   export AWS_PROFILE=academy      # perfil com as credenciais do Learner Lab
#   ./criar-ec2.sh
#
# O script e idempotente: reaproveita key pair / security group ja existentes.
# =============================================================================
set -euo pipefail

# --- Parametros --------------------------------------------------------------
PROJETO="atividade1-ec2"
REGIAO="${AWS_REGION:-us-east-1}"
TIPO="t3.micro"
DISCO_GB=8
KEY_NAME="${PROJETO}-key"
KEY_FILE="$HOME/.ssh/${KEY_NAME}.pem"
SG_NAME="${PROJETO}-sg"
NOME_INSTANCIA="web-atividade01"
USER_DATA="$(dirname "$0")/user-data.sh"

export AWS_DEFAULT_REGION="$REGIAO"
export AWS_PAGER=""

log() { printf '\n\033[1;36m==> %s\033[0m\n' "$*"; }
ok()  { printf '    \033[0;32m[ok]\033[0m %s\n' "$*"; }

# --- 0. Sanidade -------------------------------------------------------------
log "Validando credenciais e pre-requisitos"
[[ -f "$USER_DATA" ]] || { echo "ERRO: user-data.sh nao encontrado ao lado do script."; exit 1; }
IDENT=$(aws sts get-caller-identity --output json)
echo "$IDENT" | jq -r '"    Conta: \(.Account)\n    ARN:   \(.Arn)"'
ok "credenciais validas na regiao $REGIAO"

# --- 1. AMI oficial Ubuntu 26.04 LTS ----------------------------------------
log "Resolvendo a AMI mais recente do Ubuntu 26.04 LTS (Canonical)"
AMI=$(aws ssm get-parameters \
        --names /aws/service/canonical/ubuntu/server/26.04/stable/current/amd64/hvm/ebs-gp3/ami-id \
        --query 'Parameters[0].Value' --output text 2>/dev/null || true)
if [[ -z "$AMI" || "$AMI" == "None" ]]; then
  AMI=$(aws ec2 describe-images --owners 099720109477 \
          --filters "Name=name,Values=ubuntu/images/hvm-ssd*/ubuntu-*-26.04-amd64-server-*" \
                    "Name=state,Values=available" \
          --query 'sort_by(Images,&CreationDate)[-1].ImageId' --output text)
fi
ok "AMI = $AMI"

# --- 2. Rede: VPC padrao + subnet publica -----------------------------------
log "Localizando a VPC padrao e uma subnet publica"
VPC_ID=$(aws ec2 describe-vpcs --filters "Name=isDefault,Values=true" \
           --query 'Vpcs[0].VpcId' --output text)
SUBNET_ID=$(aws ec2 describe-subnets --filters "Name=vpc-id,Values=$VPC_ID" \
              --query 'sort_by(Subnets,&AvailabilityZone)[0].SubnetId' --output text)
AZ=$(aws ec2 describe-subnets --subnet-ids "$SUBNET_ID" \
       --query 'Subnets[0].AvailabilityZone' --output text)
ok "VPC $VPC_ID / subnet $SUBNET_ID ($AZ)"

# --- 3. Key pair dedicado ----------------------------------------------------
log "Preparando o par de chaves SSH"
if aws ec2 describe-key-pairs --key-names "$KEY_NAME" >/dev/null 2>&1; then
  ok "key pair '$KEY_NAME' ja existe na AWS"
  [[ -f "$KEY_FILE" ]] || echo "    AVISO: a chave privada $KEY_FILE nao esta nesta maquina."
else
  mkdir -p "$HOME/.ssh"
  aws ec2 create-key-pair --key-name "$KEY_NAME" --key-type ed25519 \
      --query 'KeyMaterial' --output text > "$KEY_FILE"
  chmod 400 "$KEY_FILE"
  ok "key pair criado; chave privada salva em $KEY_FILE (permissao 400)"
fi

# --- 4. Security group: menor privilegio -------------------------------------
log "Configurando o Security Group (principio do menor privilegio)"
MEU_IP=$(curl -sS https://checkip.amazonaws.com | tr -d '[:space:]')
SG_ID=$(aws ec2 describe-security-groups \
          --filters "Name=group-name,Values=$SG_NAME" "Name=vpc-id,Values=$VPC_ID" \
          --query 'SecurityGroups[0].GroupId' --output text 2>/dev/null || echo "None")

if [[ "$SG_ID" == "None" || -z "$SG_ID" ]]; then
  SG_ID=$(aws ec2 create-security-group --group-name "$SG_NAME" --vpc-id "$VPC_ID" \
            --description "Atividade 1 - SSH restrito ao IP do administrador, HTTP publico" \
            --query 'GroupId' --output text)
  ok "security group criado: $SG_ID"
fi

# SSH liberado APENAS para o IP publico atual do administrador (nao 0.0.0.0/0).
aws ec2 authorize-security-group-ingress --group-id "$SG_ID" \
  --ip-permissions "IpProtocol=tcp,FromPort=22,ToPort=22,IpRanges=[{CidrIp=${MEU_IP}/32,Description='SSH - admin'}]" \
  >/dev/null 2>&1 && ok "porta 22 liberada para ${MEU_IP}/32" || ok "porta 22 ja liberada para ${MEU_IP}/32"

# HTTP publico: e o servico que a atividade pede expor.
aws ec2 authorize-security-group-ingress --group-id "$SG_ID" \
  --ip-permissions "IpProtocol=tcp,FromPort=80,ToPort=80,IpRanges=[{CidrIp=0.0.0.0/0,Description='HTTP publico'}]" \
  >/dev/null 2>&1 && ok "porta 80 liberada para 0.0.0.0/0" || ok "porta 80 ja liberada"

aws ec2 create-tags --resources "$SG_ID" \
  --tags Key=Name,Value="$SG_NAME" Key=Projeto,Value="$PROJETO" >/dev/null

# --- 5. Lancamento da instancia ---------------------------------------------
log "Lancando a instancia EC2"
INSTANCE_ID=$(aws ec2 run-instances \
  --image-id "$AMI" \
  --instance-type "$TIPO" \
  --key-name "$KEY_NAME" \
  --subnet-id "$SUBNET_ID" \
  --security-group-ids "$SG_ID" \
  --associate-public-ip-address \
  --user-data "file://$USER_DATA" \
  --metadata-options "HttpTokens=required,HttpPutResponseHopLimit=2,HttpEndpoint=enabled" \
  --block-device-mappings "DeviceName=/dev/sda1,Ebs={VolumeSize=${DISCO_GB},VolumeType=gp3,Encrypted=true,DeleteOnTermination=true}" \
  --credit-specification "CpuCredits=standard" \
  --tag-specifications \
      "ResourceType=instance,Tags=[{Key=Name,Value=$NOME_INSTANCIA},{Key=Projeto,Value=$PROJETO},{Key=Ambiente,Value=laboratorio},{Key=Disciplina,Value=cloud-computing},{Key=Provisionamento,Value=aws-cli}]" \
      "ResourceType=volume,Tags=[{Key=Name,Value=${NOME_INSTANCIA}-root},{Key=Projeto,Value=$PROJETO}]" \
  --query 'Instances[0].InstanceId' --output text)
ok "instancia $INSTANCE_ID solicitada"

log "Aguardando a instancia entrar em estado 'running'"
aws ec2 wait instance-running --instance-ids "$INSTANCE_ID"
ok "running"

log "Aguardando os health checks (2/2) - pode levar 2 a 4 minutos"
aws ec2 wait instance-status-ok --instance-ids "$INSTANCE_ID"
ok "status checks 2/2 aprovados"

IP=$(aws ec2 describe-instances --instance-ids "$INSTANCE_ID" \
       --query 'Reservations[0].Instances[0].PublicIpAddress' --output text)
DNS=$(aws ec2 describe-instances --instance-ids "$INSTANCE_ID" \
       --query 'Reservations[0].Instances[0].PublicDnsName' --output text)

# --- 6. Resumo ---------------------------------------------------------------
cat <<RESUMO

============================================================
 INSTANCIA PRONTA
============================================================
 Instance ID .... $INSTANCE_ID
 Tipo ........... $TIPO
 AMI ............ $AMI (Ubuntu 26.04 LTS)
 Regiao / AZ .... $REGIAO / $AZ
 IP publico ..... $IP
 DNS publico .... $DNS
 Security Group . $SG_ID ($SG_NAME)

 LINK DE ACESSO EXTERNO:
   http://$IP
   http://$DNS

 ACESSO SSH:
   ssh -i "$KEY_FILE" ubuntu@$IP

 Obs.: o cloud-init ainda pode estar instalando pacotes por ~1-2 min.
 Acompanhe com:  ssh ... 'sudo tail -f /var/log/user-data.log'
============================================================

RESUMO

printf '%s\n' "$INSTANCE_ID" > "$(dirname "$0")/.instance-id"
