# Atividade 1 — Criação de EC2 (AWS Academy Learner Lab)

Kit completo para executar, evidenciar e entregar o laboratório.

| Arquivo | Para que serve |
|---|---|
| `GUIA.md` | Este guia — passo a passo pelo Console **e** pela CLI (uso interno, não entra na entrega) |
| `README.md` | **O relatório** — 18 seções no formato do repo do professor. É o entregável |
| `user-data.sh` | Script de provisionamento automático (cole no campo *User data*) |
| `criar-ec2.sh` | Cria tudo via AWS CLI (key pair, SG, instância) |
| `coletar-evidencias.sh` | Gera o arquivo de evidências técnicas em Markdown |
| `img/` | Prints numerados do procedimento (referenciados pelo `README.md`) |
| `evidencias/` | Saída bruta da coleta técnica |

> **Formato da entrega:** repositório GitHub com `README.md` como relatório + pasta `img/`, seguindo o modelo [andresalerno/computacao-nuvem-01](https://github.com/andresalerno/computacao-nuvem-01).

**Arquitetura do laboratório:** VPC padrão → subnet pública → EC2 `t3.micro` (Ubuntu 26.04 LTS) com IP público, Security Group liberando **22/tcp só para o seu IP** e **80/tcp para a Internet**, disco EBS gp3 criptografado, provisionamento via cloud-init.

---

## 0. Antes de começar — particularidades do Learner Lab

O AWS Academy Learner Lab **não é uma conta AWS comum**. Isso afeta o laboratório:

- **Credenciais temporárias.** Expiram quando a sessão termina (normalmente ~4 h). Ao reiniciar o lab, você precisa recopiar as credenciais.
- **Região travada em `us-east-1`.** Criar recursos em outra região falha com `UnauthorizedOperation`.
- **Sem IAM próprio.** Você não cria roles/usuários. Se precisar de perfil de instância, use o já existente `LabInstanceProfile` / `LabRole`.
- **Instâncias são paradas ao encerrar a sessão.** Elas não são apagadas, mas **o IP público muda** ao parar e iniciar de novo.
- **Orçamento limitado** (US$ 50–100). `t3.micro` custa centavos por hora — sem problema.

> ⚠️ **Consequência prática para a entrega:** o "link de acesso externo" só responde enquanto o lab estiver rodando. Veja a [seção 6](#6-sobre-o-link-de-acesso-externo-na-entrega).

### 0.1 Iniciar o lab e pegar as credenciais

1. Entre no AWS Academy → seu curso → **Modules** → **Learner Lab** → **Start Lab**.
2. Espere o círculo ao lado de *AWS* ficar **verde**.
3. Clique em **AWS Details** → ao lado de *AWS CLI*, clique em **Show**.
4. Aparece um bloco com `aws_access_key_id`, `aws_secret_access_key` e `aws_session_token` (valores diferentes a cada sessão).
5. Cole esse bloco em `C:\Users\Thigs\.aws\credentials`, **trocando o cabeçalho `[default]` por `[academy]`** — assim ele não sobrescreve seu perfil de trabalho:

   ```ini
   [academy]
   aws_access_key_id=ASIA...
   aws_secret_access_key=...
   aws_session_token=...
   ```

6. E em `C:\Users\Thigs\.aws\config` adicione:

   ```ini
   [profile academy]
   region = us-east-1
   output = json
   ```

7. Valide — deve responder com a conta e um ARN contendo `voclabs`:

```bash
AWS_PROFILE=academy aws sts get-caller-identity
```

Você também pode baixar **AWS Details → Download PEM** para usar a chave pronta `vockey`. Neste kit criamos uma chave dedicada, que é a prática melhor.

---

## 1. Caminho A — Console AWS (gera os prints do relatório)

Faça **este caminho primeiro**: ele produz as telas que viram evidência.

### 1.1 Iniciar o assistente
EC2 → **Instances** → **Launch instances**.

### 1.2 Nome e tags
- **Name:** `web-atividade01`
- Clique em **Add additional tags** e inclua — boa prática de governança, permite rastrear custo e dono:

  | Key | Value |
  |---|---|
  | `Projeto` | `atividade1-ec2` |
  | `Ambiente` | `laboratorio` |
  | `Disciplina` | `cloud-computing` |
  | `Owner` | `seu.nome` |

📸 **Print 1** — tela de nome e tags.

### 1.3 Imagem (AMI)
**Ubuntu Server 26.04 LTS (HVM), SSD Volume Type**, arquitetura **64-bit (x86)**.
Confirme o selo **Free tier eligible**.

> Por que Ubuntu LTS: suporte de segurança até 2031, ciclo previsível, sem fim de vida no meio do semestre.

📸 **Print 2** — AMI selecionada, com o ID visível.

### 1.4 Tipo de instância
**`t3.micro`** (2 vCPU, 1 GiB). Suficiente para um servidor web de laboratório — princípio de *right sizing*: dimensionar pela carga real, não "por garantia".

### 1.5 Par de chaves
**Create new key pair**:
- Nome: `atividade1-ec2-key`
- Tipo: **ED25519** (mais moderno e curto que RSA)
- Formato: **.pem**

O download acontece **uma única vez**. Guarde em `C:\Users\Thigs\.ssh\`.

⚠️ No Windows, ajuste as permissões ou o SSH recusa a chave:

```bash
icacls "C:\Users\Thigs\.ssh\atividade1-ec2-key.pem" /inheritance:r /grant:r "Thigs:R"
```

> **Nunca** escolha *Proceed without a key pair*. E não reutilize a mesma chave entre projetos diferentes.

📸 **Print 3** — criação do key pair.

### 1.6 Rede e Security Group  ← *a parte mais importante para a nota*

Em **Network settings**, clique em **Edit**:

- **VPC:** a `default`
- **Subnet:** qualquer uma (anote a AZ)
- **Auto-assign public IP:** `Enable`
- **Firewall:** *Create security group* → nome `atividade1-ec2-sg`
- Descrição: SSH restrito ao IP do administrador, HTTP público

Regras de entrada:

| Tipo | Protocolo | Porta | Origem | Descrição |
|---|---|---|---|---|
| SSH | TCP | 22 | **My IP** | Acesso administrativo |
| HTTP | TCP | 80 | Anywhere `0.0.0.0/0` | Serviço público da atividade |

> **Ponto que o professor vai olhar:** o console sugere SSH liberado para `0.0.0.0/0`. **Troque para "My IP".** Deixar a porta 22 aberta para o mundo atrai brute force em minutos. É a aplicação do *princípio do menor privilégio*.

📸 **Print 4** — regras do Security Group, com seu `IP/32` visível no SSH.

### 1.7 Armazenamento
- **8 GiB**, tipo **gp3** (mais barato e com baseline melhor que gp2)
- Clique em **Advanced** → **Encrypted: Yes** (chave padrão `aws/ebs`)

> Criptografia em repouso, sem custo adicional e sem impacto de performance. Não dá para ativar depois sem recriar o volume — por isso se faz na criação.

📸 **Print 5** — configuração do disco com *Encrypted*.

### 1.8 Detalhes avançados
- **Metadata version:** `V2 only (token required)` → bloqueia SSRF contra o IMDS, origem de vazamentos famosos de credencial.
- **Metadata response hop limit:** `2`
- **Detailed CloudWatch monitoring:** opcional (tem custo)
- **User data:** cole **todo o conteúdo de [`user-data.sh`](user-data.sh)**

O user data roda como root no primeiro boot e já entrega a máquina pronta: atualizada, com Nginx servindo a página de evidência, UFW, fail2ban, SSH endurecido e atualizações automáticas de segurança.

📸 **Print 6** — campo *User data* preenchido e IMDSv2 em *V2 only*.

### 1.9 Lançar
**Launch instance** → aguarde **Instance state: running** e **Status checks: 2/2 checks passed** (leva 2–4 min).

📸 **Print 7** — lista de instâncias com 2/2 checks.

---

## 2. Caminho B — AWS CLI (reprodutibilidade)

Mesmo resultado, versionável e auditável. Rode no Git Bash:

```bash
cd /c/Users/Thigs/claude-geral/atividade-ec2 && AWS_PROFILE=academy ./criar-ec2.sh
```

O script é idempotente (reaproveita chave e SG existentes) e ao final imprime o link de acesso e o comando SSH. O ID da instância fica salvo em `.instance-id`.

> **Isto vale ponto no relatório:** mostrar os dois caminhos evidencia que você entendeu que *Infraestrutura como Código* elimina o erro humano do clique-a-clique e torna o ambiente reproduzível.

---

## 3. Validação — a máquina está mesmo funcionando?

### 3.1 Acesso externo (HTTP)

Abra no navegador: `http://<IP_PUBLICO>`
Deve aparecer a página escura "Atividade 1 — Criação de EC2" com Instance ID, AZ, IPs e horário.

📸 **Print 8** — navegador com a página, **URL visível na barra de endereço**.

Do terminal:

```bash
curl -i http://<IP_PUBLICO>
```

### 3.2 Acesso administrativo (SSH)

```bash
ssh -i ~/.ssh/atividade1-ec2-key.pem ubuntu@<IP_PUBLICO>
```

Se o cloud-init ainda estiver rodando, acompanhe:

```bash
sudo tail -f /var/log/user-data.log
```

📸 **Print 9** — sessão SSH conectada, mostrando o hostname `web-atividade01`.

### 3.3 Conferência do hardening (dentro da instância)

```bash
sudo ufw status verbose && sudo fail2ban-client status sshd && sudo sshd -T | grep -E '^(permitrootlogin|passwordauthentication)'
```

Esperado: UFW `active` com 22 e 80; jail `sshd` ativo; `permitrootlogin no`; `passwordauthentication no`.

📸 **Print 10** — saída desses comandos.

---

## 4. Coletar as evidências técnicas automaticamente

```bash
cd /c/Users/Thigs/claude-geral/atividade-ec2 && AWS_PROFILE=academy ./coletar-evidencias.sh
```

Gera `evidencias/evidencias-AAAAMMDD-HHMM.md` com 14 blocos prontos: estado da instância, tags, status checks, criptografia do EBS, regras do SG, resposta HTTP externa, UFW, fail2ban, SSH efetivo, log do cloud-init. É só anexar ao relatório.

---

## 5. Boas práticas — o checklist que o relatório deve defender

### Na criação (*provisioning*)

| Prática | O que foi feito | Por quê |
|---|---|---|
| AMI oficial e LTS | Ubuntu 26.04 LTS da Canonical | Imagem de terceiro pode vir adulterada; LTS garante patch até 2031 |
| Right sizing | `t3.micro` | Pagar pela carga real, não por medo |
| Menor privilégio na rede | SSH só do meu `/32` | Porta 22 aberta ao mundo sofre brute force em minutos |
| Autenticação por chave | Key pair ED25519 dedicado | Senha é adivinhável; chave, não |
| Criptografia em repouso | EBS gp3 `Encrypted` | Protege o dado no volume e nos snapshots; só dá para ativar na criação |
| IMDSv2 obrigatório | `HttpTokens=required` | Fecha a via de SSRF → roubo de credencial temporária |
| Tags de governança | Projeto, Ambiente, Owner, Disciplina | Rastreia custo e responsável; sem tag não há FinOps |
| Provisionamento automatizado | cloud-init / user-data | Reprodutível, versionável, sem passo manual esquecido |

### Depois da instalação (*post-install*)

| Prática | Implementação |
|---|---|
| Atualizar tudo no primeiro boot | `apt-get update && upgrade` |
| Patch de segurança contínuo | `unattended-upgrades` habilitado |
| Firewall de host | UFW: nega entrada por padrão, libera só 22 e 80 |
| SSH endurecido | Sem root, sem senha, `MaxAuthTries 3`, timeout de sessão ociosa |
| Anti brute force | fail2ban no jail `sshd` — 4 tentativas, ban de 1 h |
| Superfície mínima no serviço | `server_tokens off` + headers de segurança no Nginx |
| Hora sincronizada | `chrony` + timezone `America/Sao_Paulo` (log correlacionável) |
| Serviço resiliente a reboot | `systemctl enable nginx` e unidade que regenera a página |
| Verificação antes de aplicar | `nginx -t` e `sshd -t` antes de recarregar os serviços |

### O que fica fora do laboratório, mas é o próximo passo em produção

HTTPS com certificado (ACM + ALB, ou Let's Encrypt), acesso por **SSM Session Manager** em vez de SSH exposto, instância em **subnet privada** atrás de load balancer, backup por **snapshot automatizado** (AWS Backup / DLM), logs e métricas no **CloudWatch Agent**, e **Auto Scaling** a partir de uma AMI dourada.

> Citar isso no relatório mostra maturidade: você sabe a diferença entre um laboratório e um ambiente produtivo.

---

## 6. Sobre o "link de acesso externo" na entrega

O Learner Lab **para a instância** quando a sessão encerra, e o IP público muda ao religar. Para a entrega não quebrar:

1. **Reinicie o lab e a instância pouco antes de enviar**, pegue o IP novo e coloque no relatório.
2. Deixe uma linha explícita no relatório: *"O link responde enquanto a sessão do AWS Academy Learner Lab estiver ativa; ambiente disponível sob demanda."*
3. **Garanta a prova independente do link:** print da página com a URL visível + saída do `curl -i` + o arquivo de evidências. Isso comprova o funcionamento mesmo se o avaliador abrir depois do lab expirar.
4. Se o seu lab permitir **Elastic IP**, associe um: o endereço passa a ser fixo entre stop/start.

Para descobrir o IP atual a qualquer momento:

```bash
AWS_PROFILE=academy aws ec2 describe-instances --instance-ids $(cat .instance-id) --query "Reservations[0].Instances[0].PublicIpAddress" --output text
```

---

## 7. Encerramento e custo

Enquanto ainda estiver trabalhando, **Stop** (não Terminate) preserva o disco e para a cobrança de CPU:

```bash
AWS_PROFILE=academy aws ec2 stop-instances --instance-ids $(cat .instance-id)
```

Depois que a atividade for aceita, remova tudo para não consumir o orçamento do lab:

```bash
AWS_PROFILE=academy aws ec2 terminate-instances --instance-ids $(cat .instance-id)
```
