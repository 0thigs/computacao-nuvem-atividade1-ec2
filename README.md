# Relatório de Evidências – Instância AWS EC2

**Atividade 1 – Criação de EC2**

| | |
|---|---|
| **Aluno** | Thiago Martins de Carvalho |
| **Disciplina** | Computação em Nuvem |
| **Data de execução** | 18/08/2026 (provisionamento) · 27/08/2026 (revalidação após reinício) |
| **Ambiente** | AWS Academy Learner Lab (`ALLv2PT-BR-LTI13-183540`) |
| **Região** | `us-east-1` (Norte da Virgínia) |

> ### 🔗 Prova de funcionamento — acesso externo
>
> <http://32.196.226.209>
>
> Servidor web publicado pela instância criada nesta atividade. Responde enquanto a sessão
> do AWS Academy Learner Lab estiver ativa; ver a nota de disponibilidade na seção 17.

---

## 1. Objetivo

Criar, configurar e colocar em operação uma máquina virtual na Amazon Web Services por meio do serviço **Amazon EC2**, aplicando boas práticas de instanciação e de pós-instalação, e comprovar seu funcionamento através do acesso externo a um servidor web publicado no endereço IPv4 público da instância.

O laboratório percorre o ciclo completo: seleção da imagem, dimensionamento, autenticação por chave assimétrica, configuração de rede e regras de firewall, conexão administrativa remota, atualização do sistema, instalação e validação do serviço web, endurecimento de segurança e análise de custos sob a ótica de FinOps.

---

## 2. Criação da máquina virtual

A instância foi provisionada pelo console do Amazon EC2 com os parâmetros abaixo.

| Parâmetro | Valor adotado |
|---|---|
| Nome (tag `Name`) | `web-atividade01` |
| Sistema operacional | Ubuntu Server 26.04 LTS (HVM), 64-bit x86 |
| AMI ID | ``ami-0b6d9d3d33ba97d99`` |
| Tipo de instância | `t3.micro` – 2 vCPU, 1 GiB RAM |
| Par de chaves | `atividade1-ec2-key` – algoritmo **ED25519**, formato `.pem` |
| Armazenamento | EBS **gp3**, 8 GiB, **criptografado** (chave `aws/ebs`) |
| VPC | Padrão da conta — `vpc-0a0490d2eab05cbb7` (`172.31.0.0/16`) |
| Sub-rede | `subnet-0604c7e773ec8c49d` — pública, com atribuição automática de IPv4 público |
| Zona de disponibilidade | `us-east-1d` |
| Security Group | `atividade1-ec2-sg` |
| Serviço de metadados | **IMDSv2 obrigatório** (`HttpTokens = required`) |
| Instance ID | `i-03bebbf1e6282d69f` |
| IPv4 público | `32.196.226.209` |

**Justificativa das escolhas principais:**

- **Ubuntu Server 26.04 LTS** — imagem oficial publicada pela Canonical, com suporte de segurança garantido até 2031. Optou-se por uma imagem oficial em vez de AMI de terceiros do Marketplace para evitar cadeia de fornecimento não auditada.
- **`t3.micro`** — aplicação do princípio de *right-sizing*: o dimensionamento acompanha a carga real de um servidor web de laboratório. É elegível ao Free Tier e compatível com o orçamento de US$ 50 do Learner Lab.
- **EBS gp3** — entrega desempenho de baseline garantido (3.000 IOPS) a custo inferior ao gp2, independentemente do tamanho do volume.
- **Criptografia do volume habilitada na criação** — a criptografia em repouso do EBS **não pode ser ativada depois** sem recriar o volume; por isso é decisão de momento de provisionamento.
- **IMDSv2 obrigatório** — impede que uma falha de SSRF na aplicação alcance o endpoint de metadados `169.254.169.254` e extraia credenciais temporárias da instância.

![Painel do EC2 antes da criação](img/01_painel_ec2.png)
*Ponto de partida: nenhuma instância em execução, custo acumulado US$ 0,00.*

![Nomeação da instância](img/02_nome_tags.png)

![Tipo de instância](img/03_tipo_instancia.png)
*O console exibe o preço por hora de cada licença de sistema operacional — base da análise da seção 18.7.*

![Par de chaves selecionado](img/04_key_pair.png)

![Volume EBS criptografado](img/08_storage_cripto.png)
*Volume gp3 de 8 GiB com criptografia habilitada na criação e `Excluir no encerramento: Sim`.*

![Lançamento concluído](img/09_lancamento_exito.png)

![Instância em execução](img/10_instancia_running.png)
*Estado `Executando`, 3/3 verificações aprovadas, AZ `us-east-1d`, IPv4 público atribuído.*

---

## 3. Escolha do par de chaves SSH

Foi criado um par de chaves **dedicado a esta atividade**, com algoritmo **ED25519**, em vez de reutilizar a chave compartilhada `vockey` fornecida pelo Learner Lab.

**Por que ED25519 e não RSA:**

| Critério | ED25519 | RSA 2048/4096 |
|---|---|---|
| Segurança | ~128 bits, equivalente a RSA 3072 | Exige 3072+ bits para segurança equivalente |
| Tamanho da chave | 68 bytes | 400–800 bytes |
| Velocidade de handshake | Superior | Inferior |
| Resistência a implementação falha | Curva com parâmetros fixos e verificados | Sensível a geração de números aleatórios fracos |

**Por que uma chave dedicada:** a chave `vockey` é compartilhada entre todos os laboratórios do ambiente. Uma chave por projeto limita o raio de impacto caso o arquivo privado vaze — se comprometida, apenas esta instância é afetada.

A chave privada foi armazenada localmente em `C:\Users\Thigs\.ssh\atividade1-ec2-key.pem`. O download da chave privada ocorre **uma única vez** no momento da criação; a AWS não a armazena.

---

## 4. Configurações de rede

| Elemento | Configuração | Justificativa |
|---|---|---|
| VPC | `vpc-0a0490d2eab05cbb7` (padrão, `172.31.0.0/16`) | Já possui Internet Gateway e tabela de rotas configurados; adequado a um laboratório de instância única |
| Sub-rede | `subnet-0604c7e773ec8c49d`, pública, na AZ `us-east-1d` (`use1-az1`) | Necessária para que a instância receba IPv4 público e seja alcançável pela Internet |
| IPv4 público | Atribuição automática habilitada | É o endereço usado como prova final de entrega |
| Roteamento | Rota `0.0.0.0/0` → Internet Gateway | Permite tráfego de entrada e saída com a Internet |
| Security Group | `atividade1-ec2-sg` | Firewall com estado, aplicado no nível da VPC |

### Regras de entrada do Security Group

| Tipo | Protocolo | Porta | Origem | Finalidade |
|---|---|---|---|---|
| SSH | TCP | 22 | **`201.75.170.xx/32`** | Acesso administrativo, restrito ao endereço do administrador |
| HTTP | TCP | 80 | `0.0.0.0/0` | Serviço web público — objeto da prova de entrega |

> **Decisão deliberada de segurança:** o console da AWS sugere liberar a porta 22 para `0.0.0.0/0`. Essa configuração foi **rejeitada**. Uma porta 22 aberta para toda a Internet começa a receber tentativas automatizadas de força bruta em poucos minutos. A regra foi restringida ao endereço IPv4 público do administrador em notação `/32`, aplicando o **princípio do menor privilégio**. A porta 80 permanece pública porque essa exposição é o próprio objetivo funcional da atividade.

### Regras de saída

Mantida a regra padrão (`0.0.0.0/0`, todo o tráfego), necessária para que a instância baixe atualizações de pacotes dos repositórios do Ubuntu.

![Configuração de rede](img/05_rede_vpc_subnet.png)

![Nomeação do Security Group](img/06_sg_nome_descricao.png)

![Regras do Security Group](img/07_sg_regras.png)
*Porta 22 restrita ao `/32` do administrador; porta 80 pública, conforme o objetivo da atividade.*

---

## 5. Resumo das decisões de rede

| Decisão | Alternativa descartada | Motivo da escolha |
|---|---|---|
| VPC padrão | VPC customizada | Sem ganho de segurança para instância única; adiciona complexidade sem benefício no escopo do laboratório |
| Sub-rede pública | Sub-rede privada + NAT Gateway | A atividade exige acesso externo direto; NAT Gateway ainda geraria custo contínuo no orçamento do lab |
| SSH restrito a `/32` | SSH aberto em `0.0.0.0/0` | Reduz drasticamente a superfície de ataque sem perda de funcionalidade |
| HTTP em `0.0.0.0/0` | Restrição por IP | A publicação para a Internet é o requisito funcional da entrega |
| Security Group + UFW | Apenas Security Group | **Defesa em profundidade**: o SG filtra antes do pacote chegar à instância; o UFW filtra dentro do sistema operacional. Uma regra de SG alterada por engano não expõe a máquina de imediato |
| IPv4 público dinâmico | Elastic IP | Elastic IP não associado é cobrado; no Learner Lab o endereço é reatribuído a cada início de sessão, e o custo não se justifica no escopo |

---

## 6. Conexão com a máquina pelo terminal local

A conexão administrativa foi estabelecida a partir do Windows, via OpenSSH:

```powershell
ssh -i "C:\Users\Thigs\.ssh\atividade1-ec2-key.pem" ubuntu@32.196.226.209
```

### Confirmação da host key

No primeiro acesso, o cliente exibe a impressão digital ED25519 do servidor e solicita confirmação. Aceitar essa impressão registra o host em `known_hosts` e protege contra ataques de intermediário nas conexões seguintes.

### Erro `UNPROTECTED PRIVATE KEY FILE` e correção com `icacls`

O OpenSSH recusa chaves privadas legíveis por outros usuários. No Windows, o arquivo baixado herda permissões amplas do diretório e o cliente retorna:

```
@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@
@         WARNING: UNPROTECTED PRIVATE KEY FILE!          @
@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@
Permissions for 'atividade1-ec2-key.pem' are too open.
```

Correção — consulta, remoção da herança e concessão de leitura apenas ao próprio usuário:

```powershell
icacls "C:\Users\Thigs\.ssh\atividade1-ec2-key.pem"
icacls "C:\Users\Thigs\.ssh\atividade1-ec2-key.pem" /inheritance:r
icacls "C:\Users\Thigs\.ssh\atividade1-ec2-key.pem" /grant:r "Thigs:R"
icacls "C:\Users\Thigs\.ssh\atividade1-ec2-key.pem"
```

O `/inheritance:r` remove as permissões herdadas do diretório pai e o `/grant:r "<usuario>:R"` concede leitura exclusivamente ao dono — equivalente ao `chmod 400` do Linux.

### Confirmação do acesso

```bash
whoami     # ubuntu
hostname   # web-atividade01
```

```
$ ssh -i ~/.ssh/atividade1-ec2-key.pem ubuntu@32.196.226.209

$ whoami
ubuntu
$ hostname
web-atividade01
$ uptime -p
up 5 minutes
```

O acesso ocorre com o usuário não privilegiado `ubuntu`, e não como `root` — o login direto de root está desabilitado (seção 14.3).

---

## 7. Representação da arquitetura de rede

```
                          Internet
                              |
                  [ Internet Gateway (igw) ]
                              |
        +---------------------------------------------+
        |   VPC padrao  172.31.0.0/16   (us-east-1)    |
        |                                             |
        |   +-------------------------------------+   |
        |   |  Sub-rede publica  us-east-1d   |   |
        |   |                                     |   |
        |   |    +---------------------------+    |   |
        |   |    |  EC2  web-atividade01     |    |   |
        |   |    |  t3.micro / Ubuntu 26.04  |    |   |
        |   |    |  EBS gp3 8 GiB (cripto)   |    |   |
        |   |    |                           |    |   |
        |   |    |  UFW  (firewall de host)  |    |   |
        |   |    |  Nginx  ->  :80           |    |   |
        |   |    +---------------------------+    |   |
        |   |                                     |   |
        |   +-------------------------------------+   |
        |                                             |
        |   Security Group  atividade1-ec2-sg         |
        |     entrada  22/tcp  <-  201.75.170.xx/32      |
        |     entrada  80/tcp  <-  0.0.0.0/0          |
        |     saida    all     ->  0.0.0.0/0          |
        +---------------------------------------------+

   Camadas de filtragem (defesa em profundidade):
     1. Security Group  - nivel VPC, antes do pacote chegar a instancia
     2. UFW             - nivel sistema operacional, dentro da instancia
```

---

## 8. Atualização do sistema operacional

Primeira ação após o provisionamento — uma imagem base sempre está defasada em relação às correções de segurança publicadas desde sua construção.

```bash
sudo apt-get update
sudo apt-get upgrade -y
```

Verificação dos pacotes pendentes:

```
$ apt list --upgradable

base-files/resolute-updates 14ubuntu6.2 [upgradable from: 14ubuntu6.1]
bind9-dnsutils/resolute-updates,resolute-security 1:9.20.24-1ubuntu0.2 [...]
bind9-host/resolute-updates,resolute-security 1:9.20.24-1ubuntu0.2 [...]
bind9-libs/resolute-updates,resolute-security 1:9.20.24-1ubuntu0.2 [...]
console-setup-linux/resolute-updates 1.237ubuntu3.1 [...]
```

Ao término do provisionamento, em 18/08/2026, não restava nenhum pacote pendente. A verificação acima foi refeita em 27/08/2026 e passou a listar atualizações novas — inclusive de segurança, marcadas como `resolute-security`.

Isso não indica falha do `unattended-upgrades`: entre as duas datas a instância permaneceu **desligada** pelo encerramento das sessões do laboratório, e um serviço parado não aplica correção alguma. O `unattended-upgrades` roda por temporizador do `systemd`, que só dispara com a máquina em execução.

O caso ilustra uma limitação real de servidores intermitentes: a janela de exposição de uma máquina que permanece desligada por semanas se abre inteira no instante em que ela volta ao ar, ainda com o software da última vez que rodou. Em produção, é um dos motivos pelos quais se prefere substituir instâncias a partir de uma AMI atualizada em vez de religar instâncias antigas.

### Correções de segurança contínuas

Atualizar uma vez resolve o presente, não o futuro. Foi habilitado o `unattended-upgrades`, que aplica automaticamente as correções de segurança publicadas:

```bash
sudo apt-get install -y unattended-upgrades
```

`/etc/apt/apt.conf.d/20auto-upgrades`:

```
APT::Periodic::Update-Package-Lists "1";
APT::Periodic::Unattended-Upgrade "1";
APT::Periodic::AutocleanInterval "7";
```

---

## 9. Instalação do servidor web

```bash
sudo apt-get install -y nginx
sudo systemctl enable --now nginx
systemctl status nginx
```

O `systemctl enable` garante que o serviço volte automaticamente após reinicialização — requisito de qualquer serviço que se pretenda disponível.

### Redução da superfície de exposição

Configuração adicional em `/etc/nginx/conf.d/hardening.conf`:

```nginx
server_tokens off;
add_header X-Frame-Options        "SAMEORIGIN" always;
add_header X-Content-Type-Options "nosniff"    always;
add_header Referrer-Policy        "no-referrer-when-downgrade" always;
```

- `server_tokens off` — omite a versão do Nginx nos cabeçalhos e páginas de erro, dificultando a identificação de vulnerabilidades específicas da versão.
- Cabeçalhos de segurança — mitigam *clickjacking* e *MIME sniffing*.

Validação da sintaxe antes de aplicar (prática que evita derrubar o serviço com um erro de digitação):

```bash
sudo nginx -t
sudo systemctl reload nginx
```

```
$ systemctl is-active nginx
active
$ systemctl is-enabled nginx
enabled
$ nginx -v
nginx version: nginx/1.28.3 (Ubuntu)
```

O retorno `enabled` é o que garante que o serviço volta sozinho após reinicialização — verificado na prática quando a instância foi religada entre sessões do laboratório.

---

## 10. Criação da página de validação

A página não é estática: ela é **gerada na própria instância**, consultando o serviço de metadados da EC2. Isso comprova que o conteúdo exibido no navegador vem realmente da máquina provisionada.

A consulta usa **IMDSv2**, que exige a obtenção prévia de um token:

```bash
TOKEN=$(curl -sS -X PUT "http://169.254.169.254/latest/api/token" \
        -H "X-aws-ec2-metadata-token-ttl-seconds: 300")

curl -sS -H "X-aws-ec2-metadata-token: $TOKEN" \
     http://169.254.169.254/latest/meta-data/instance-id
```

A página resultante exibe: hostname, Instance ID, tipo de instância, região e zona de disponibilidade, IPs público e privado, AMI, versão do sistema operacional, versão do kernel, versão do Nginx e o horário de geração.

O script `/usr/local/bin/gerar-evidencia.sh` é executado a cada inicialização por meio de uma unidade `systemd`, de modo que a página se mantém correta mesmo quando o IPv4 público muda entre sessões do laboratório.

> Todo o conteúdo desta seção, das seções 8 e 9 e das boas práticas da seção 14 foi aplicado automaticamente no primeiro boot via **`user-data` (cloud-init)** — ver [`user-data.sh`](user-data.sh). O log completo da execução fica em `/var/log/user-data.log`.

---

## 11. Validação local

Teste do serviço a partir da própria instância, isolando a aplicação de eventuais problemas de rede:

```bash
curl -I http://localhost
```

Resposta esperada:

```
HTTP/1.1 200 OK
Server: nginx
Content-Type: text/html
```

### Verificação da porta em escuta

```bash
sudo ss -tlnp | grep :80
```

### Verificação do firewall de host

```bash
sudo ufw status verbose
```

Resultado esperado: `Status: active`, política padrão de entrada `deny`, com liberação apenas de `22/tcp` e `80/tcp`.

```
$ curl -sS -I http://localhost

HTTP/1.1 200 OK
Server: nginx
Date: Thu, 27 Aug 2026 13:25:13 GMT
Content-Type: text/html
Content-Length: 2263
Last-Modified: Thu, 27 Aug 2026 13:20:21 GMT
```

```
$ sudo ufw status verbose

Status: active
Logging: on (low)
Default: deny (incoming), allow (outgoing), disabled (routed)
New profiles: skip

To                         Action      From
--                         ------      ----
22/tcp (OpenSSH)           ALLOW IN    Anywhere
80/tcp (Nginx HTTP)        ALLOW IN    Anywhere
22/tcp (OpenSSH (v6))      ALLOW IN    Anywhere (v6)
80/tcp (Nginx HTTP (v6))   ALLOW IN    Anywhere (v6)
```

A política padrão `deny (incoming)` é o ponto central: tudo é negado por omissão, e apenas as duas portas necessárias foram liberadas explicitamente.

---

## 12. Validação externa

Teste realizado a partir de fora da AWS, exercitando o caminho completo — Internet Gateway, tabela de rotas, Security Group, UFW e Nginx:

```
$ curl -sS -I http://32.196.226.209

HTTP/1.1 200 OK
Server: nginx
Date: Wed, 19 Aug 2026 03:39:41 GMT
Content-Type: text/html
Content-Length: 2267
Last-Modified: Wed, 19 Aug 2026 02:59:28 GMT
Connection: keep-alive
ETag: "6a851c10-8db"
X-Frame-Options: SAMEORIGIN
X-Content-Type-Options: nosniff
Referrer-Policy: no-referrer-when-downgrade
Accept-Ranges: bytes
```

A resposta confirma três coisas de uma vez: o serviço responde publicamente (`200 OK`), a versão do servidor está oculta (`Server: nginx`, sem número de versão) e os cabeçalhos de segurança configurados estão sendo aplicados.

Conteúdo servido, extraído da página:

```
Hostname             = web-atividade01
Instance ID          = i-03bebbf1e6282d69f
Tipo de instancia    = t3.micro
Regiao / AZ          = us-east-1 / us-east-1d
IP publico           = 32.196.226.209
IP privado           = 172.31.0.129
AMI                  = ami-0b6d9d3d33ba97d99
Sistema operacional  = Ubuntu 26.04 LTS
Kernel               = 7.0.0-1006-aws
Servidor web         = nginx/1.28.3 (Ubuntu)
```

A instância foi parada e reiniciada entre sessões do laboratório, recebendo um novo IPv4 público. A página foi **regenerada automaticamente no boot** pela unidade `gerar-evidencia.service`, já exibindo o endereço novo, sem qualquer intervenção manual.

Todos os valores são lidos em tempo de execução do serviço de metadados da própria instância — o que comprova que a página é servida pela máquina provisionada nesta atividade, e não por conteúdo estático preparado previamente.

Acesso pelo navegador em <http://32.196.226.209>:

![Acesso externo pelo navegador](img/11_website_running.png)
*Página servida pela instância, acessada pela Internet no endereço `32.196.226.209`.*

## 13. Dificuldades encontradas e soluções

### 13.1 Servidor web sem resposta mesmo com a instância aprovada em 3/3

Após a instância atingir `Executando` com **3/3 verificações aprovadas**, o endereço `http://32.196.226.209` continuava sem responder.

O diagnóstico foi feito por eliminação, testando as duas portas separadamente a partir da máquina local:

```powershell
Test-NetConnection -ComputerName 32.196.226.209 -Port 22   # ABERTA
Test-NetConnection -ComputerName 32.196.226.209 -Port 80   # fechada
```

A porta 22 respondendo provou que a instância estava viva, que o roteamento pelo Internet Gateway funcionava e que o Security Group aplicava as regras corretamente — restando apenas o serviço web como causa possível. O acesso por SSH confirmou:

```
cloud-init status  ->  running
apt-get -y ... upgrade   (ainda em execução)
```

**Causa:** as verificações de status da AWS atestam que a *instância* inicializou — não que o provisionamento terminou. O `user-data` ainda executava o `apt-get upgrade`, com cerca de 100 pacotes, numa imagem 26.04 recém-publicada e num `t3.micro` operando em modo de créditos `Padrão`.

**Solução:** aguardar a conclusão, monitorando com `cloud-init status --wait`.

**Lição:** "3/3 checks" e "aplicação pronta" são coisas distintas. É exatamente por isso que, em produção, o health check de um load balancer aponta para um endpoint da aplicação e não para a disponibilidade da instância.

### 13.2 Diretiva `server_tokens` duplicada abortou o provisionamento

Concluído o `user-data`, o `cloud-init status` retornava **`error`**. O log expôs a causa:

```
nginx: [emerg] "server_tokens" directive is duplicate in /etc/nginx/conf.d/hardening.conf:1
nginx: configuration file /etc/nginx/nginx.conf test failed
```

**Causa:** o `nginx.conf` do Ubuntu 26.04 já traz a diretiva definida como `server_tokens build;` — acompanhada, inclusive, do comentário *"Recommended practice is to turn this off"*. O arquivo de hardening a declarou uma segunda vez, e o Nginx rejeita a duplicidade. Como o script executa sob `set -e`, a falha do `nginx -t` **abortou a execução naquele ponto**.

**Por que o site funcionava mesmo assim:** o pacote `nginx` do Ubuntu inicia e habilita o serviço já na instalação. O servidor estava no ar com a configuração carregada *antes* de o arquivo de hardening existir — e o cabeçalho de resposta denunciava isso, exibindo `Server: nginx/1.28.3 (Ubuntu)`.

**O risco real:** o arquivo inválido permanecia em disco. No `reboot` ou `reload` seguinte, o Nginx **não subiria**. Uma falha latente, invisível enquanto ninguém reiniciasse o serviço.

**Solução:** remover a diretiva do arquivo de hardening e alterar a já existente no `nginx.conf`:

```bash
sudo sed -i '/server_tokens/d' /etc/nginx/conf.d/hardening.conf
sudo sed -i 's/server_tokens .*/server_tokens off;/' /etc/nginx/nginx.conf
sudo nginx -t && sudo systemctl reload nginx
```

Efeito confirmado nos cabeçalhos HTTP obtidos externamente:

| Cabeçalho | Antes | Depois |
|---|---|---|
| `Server` | `nginx/1.28.3 (Ubuntu)` | `nginx` |
| `X-Frame-Options` | ausente | `SAMEORIGIN` |
| `X-Content-Type-Options` | ausente | `nosniff` |
| `Referrer-Policy` | ausente | `no-referrer-when-downgrade` |

O `user-data.sh` anexo a este relatório já incorpora a correção.

**Validação posterior:** ao encerrar a sessão do laboratório, a instância foi desligada e depois reiniciada. O Nginx subiu normalmente e os cabeçalhos de hardening continuaram presentes — confirmando que a correção era necessária e suficiente. Sem ela, este seria exatamente o reinício em que o serviço teria deixado de subir.

**Lição:** foi justamente o `nginx -t` antes do `reload` que expôs a falha, em vez de deixá-la latente até um reinício futuro. Validar configuração antes de aplicá-la não é formalidade.

### 13.3 `icacls` com nome de usuário simples gerou ACL inválida

Ao corrigir as permissões da chave privada no Windows, o comando com o nome curto produziu uma entrada malformada:

```powershell
icacls "...\atividade1-ec2-key.pem" /inheritance:r /grant:r "Thigs:R"
#  resultado:  THIGS\:(R)      <- domínio "THIGS", conta vazia
```

O SSH passou a recusar a chave com `Load key ...: Permission denied` — agora sem **nenhuma** permissão válida, situação pior que a original.

**Solução:** redefinir a ACL e conceder à conta qualificada:

```powershell
icacls "...\atividade1-ec2-key.pem" /reset
icacls "...\atividade1-ec2-key.pem" /inheritance:r /grant:r "$env:USERDOMAIN\$env:USERNAME:R"
#  resultado:  THIGS\Thigs:(R)
```

**Lição:** o `icacls` interpreta um nome não qualificado como domínio quando ele coincide com o nome da máquina. Convém sempre conferir a ACL resultante em vez de confiar na mensagem "processados com sucesso" — ela informa que o comando executou, não que o resultado está correto.

## 14. Boas práticas aplicadas

### 14.1 Na instanciação

| Prática | Implementação | Por que importa |
|---|---|---|
| Imagem oficial e LTS | Ubuntu 26.04 LTS da Canonical | Evita software adulterado e garante correções até 2031 |
| Right-sizing | `t3.micro` | Dimensionamento pela carga real, sem desperdício de orçamento |
| Menor privilégio na rede | SSH liberado apenas para `201.75.170.xx/32` | Porta 22 aberta ao mundo sofre força bruta em minutos |
| Autenticação assimétrica | Par de chaves ED25519 dedicado | Senha é adivinhável; chave, não. Chave por projeto limita o raio de impacto |
| Criptografia em repouso | EBS gp3 com `Encrypted = true` | Protege dados no volume e nos snapshots; só pode ser ativada na criação |
| Proteção do IMDS | IMDSv2 obrigatório, hop limit 2 | Bloqueia SSRF contra o endpoint de metadados |
| Governança por etiquetas | `Name`, `Projeto`, `Ambiente`, `Disciplina`, `Owner` | Sem tag não há rastreio de custo nem de responsável |
| Provisionamento automatizado | `user-data` / cloud-init | Elimina passo manual esquecido; ambiente reproduzível |
| Infraestrutura como código | Script AWS CLI [`criar-ec2.sh`](criar-ec2.sh) | Recriação idêntica e auditável do ambiente |

### 14.2 Após a instalação

| Prática | Implementação |
|---|---|
| Atualização completa no primeiro boot | `apt-get update && apt-get upgrade` |
| Correções de segurança contínuas | `unattended-upgrades` habilitado |
| Firewall de host | UFW com política padrão `deny incoming`, liberando somente 22 e 80 |
| Endurecimento do SSH | `PermitRootLogin no`, `PasswordAuthentication no`, `MaxAuthTries 3`, `X11Forwarding no`, timeout de sessão ociosa |
| Proteção contra força bruta | `fail2ban` no jail `sshd` — 4 tentativas em 10 min resultam em bloqueio de 1 h |
| Superfície mínima no serviço web | `server_tokens off` e cabeçalhos de segurança |
| Sincronização de horário | `chrony` e fuso `America/Sao_Paulo`, tornando os logs correlacionáveis |
| Resiliência a reinicialização | `systemctl enable nginx` e unidade que regenera a página de evidência |
| Validação antes de aplicar | `sshd -t` e `nginx -t` executados antes de recarregar os serviços |
| Rastreabilidade | Log integral do provisionamento em `/var/log/user-data.log` |

### 14.3 Verificação objetiva do endurecimento

```
$ sudo fail2ban-client status sshd
Status for the jail: sshd
|- Filter
|  |- Currently failed: 0
|  |- Total failed:     0
|  `- Journal matches:  _SYSTEMD_UNIT=ssh.service + _COMM=sshd
`- Actions
   |- Currently banned: 0
   |- Total banned:     0
   `- Banned IP list:

$ sudo sshd -T | grep -E '^(permitrootlogin|passwordauthentication|maxauthtries|x11forwarding)'
maxauthtries 3
permitrootlogin no
passwordauthentication no
x11forwarding no

$ systemctl is-enabled unattended-upgrades
enabled
```

O contador `Total banned: 0` reflete a eficácia da restrição de rede: como a porta 22 só aceita conexões do `/32` do administrador, as tentativas automatizadas de força bruta sequer alcançam o `sshd` para serem contabilizadas pelo fail2ban. As duas camadas se reforçam.

---

## 15. Melhorias para ambiente de produção

O ambiente entregue é adequado a um laboratório, mas **não** a produção. As lacunas e seus encaminhamentos:

| Lacuna | Encaminhamento em produção |
|---|---|
| Tráfego em HTTP, sem criptografia em trânsito | HTTPS com certificado — AWS Certificate Manager + Application Load Balancer, ou Let's Encrypt na própria instância |
| SSH exposto à Internet | **AWS Systems Manager Session Manager** — acesso sem porta aberta, com registro auditável de sessão |
| Instância em sub-rede pública | Sub-rede privada atrás de load balancer, com saída via NAT Gateway |
| Ausência de backup | Snapshots automatizados via AWS Backup ou Data Lifecycle Manager |
| Observabilidade limitada | CloudWatch Agent para métricas de memória e disco, e centralização de logs |
| Ponto único de falha | AMI dourada + Auto Scaling Group distribuído em múltiplas zonas de disponibilidade |
| Configuração e segredos no host | IAM Role de instância + Parameter Store / Secrets Manager |
| Provisionamento por script imperativo | Terraform ou CloudFormation, com estado versionado e revisão por *pull request* |
| Ausência de detecção de ameaças | GuardDuty, AWS Config e Security Hub |

---

## 16. Evidências do laboratório

### 16.1 Capturas do procedimento

| # | Arquivo | Conteúdo |
|---|---|---|
| 1 | `img/01_painel_ec2.png` | Painel do EC2 antes da criação — nenhuma instância, custo US$ 0,00 |
| 2 | `img/02_nome_tags.png` | Nomeação da instância como `web-atividade01` |
| 3 | `img/03_tipo_instancia.png` | Tipo `t3.micro` com o preço por hora de cada licença de SO |
| 4 | `img/04_key_pair.png` | Par de chaves `atividade1-ec2-key` selecionado |
| 5 | `img/05_rede_vpc_subnet.png` | VPC padrão, sub-rede `us-east-1d`, IPv4 público habilitado |
| 6 | `img/06_sg_nome_descricao.png` | Security Group nomeado `atividade1-ec2-sg`, com descrição |
| 7 | `img/07_sg_regras.png` | Regras: SSH restrito ao `/32` do administrador, HTTP público |
| 8 | `img/08_storage_cripto.png` | Volume gp3 8 GiB criptografado, chave `aws/ebs`, exclusão no encerramento |
| 9 | `img/09_lancamento_exito.png` | Confirmação do lançamento com o Instance ID |
| 10 | `img/10_instancia_running.png` | Instância `Executando`, 3/3 verificações, IPv4 público atribuído |

### 16.2 Evidências técnicas coletadas por linha de comando

Verificações executadas na instância e a partir da máquina local, reproduzidas ao longo das seções 11, 12 e 13:

| Verificação | Comando | Seção |
|---|---|---|
| Resposta HTTP externa e cabeçalhos de segurança | `curl -sS -I http://32.196.226.209` | 12 |
| Conteúdo servido pela instância | `curl -sS http://32.196.226.209` | 12 |
| Alcance das portas a partir da Internet | `Test-NetConnection -Port 22` / `-Port 80` | 13.1 |
| Conclusão do provisionamento | `cloud-init status --wait` | 13.1 |
| Firewall de host | `sudo ufw status verbose` | 11 |
| Proteção contra força bruta | `sudo fail2ban-client status sshd` | 14.3 |
| Configuração efetiva do SSH | `sudo sshd -T \| grep permitrootlogin` | 14.3 |
| Validação da configuração do Nginx | `sudo nginx -t` | 13.2 |
| Log do provisionamento automatizado | `sudo tail /var/log/user-data.log` | 13.2 |

### 16.3 Coletor automatizado

O script [`coletar-evidencias.sh`](coletar-evidencias.sh) reúne, num único arquivo Markdown, catorze verificações consultadas diretamente na API da AWS e na instância — estado e configuração, tags, *status checks*, criptografia do volume, regras do Security Group, resposta HTTP, recursos do sistema, Nginx, UFW, fail2ban, SSH efetivo, atualizações automáticas, pacotes pendentes e log do cloud-init.

## 17. Prova final de entrega

A prova final do funcionamento da máquina consiste no **acesso externo ao servidor web**.

> ### 🔗 Link externo: <http://32.196.226.209>

Ao acessar esse endereço, é apresentada a página de validação gerada pela própria instância, exibindo Instance ID, tipo, região e zona de disponibilidade, IPs, AMI, versão do sistema operacional e horário de geração — o que comprova que a infraestrutura provisionada está funcionando corretamente e que o conteúdo se origina da máquina criada nesta atividade.

**Nota sobre a disponibilidade do link:** o AWS Academy Learner Lab encerra as sessões após 4 horas e desliga as instâncias EC2; ao reiniciar, um novo IPv4 público é atribuído. O endereço acima responde enquanto a sessão do laboratório estiver ativa, e o ambiente pode ser reativado sob demanda — o script [`criar-ec2.sh`](criar-ec2.sh) permite recriá-lo integralmente. As evidências das seções 11, 12 e 16 comprovam o funcionamento no momento da execução, de forma independente da disponibilidade instantânea do link.

---

## 18. Estimativa de custos e aplicação de conceitos FinOps

Valores de referência para a região `us-east-1`, sob demanda, com mês de 730 horas.

### 18.1 Custo da instância EC2

`t3.micro` sob demanda: **US$ 0,0104/hora**.

```
0,0104 × 730 h = US$ 7,59 / mês
```

### 18.2 Custo de armazenamento

Volume EBS gp3: **US$ 0,08 por GB-mês**.

```
0,08 × 8 GB = US$ 0,64 / mês
```

### 18.3 Custo do endereço IPv4 público

Desde fevereiro de 2024 a AWS cobra por **todo** endereço IPv4 público, associado ou não: **US$ 0,005/hora**.

```
0,005 × 730 h = US$ 3,65 / mês
```

### 18.4 Estimativa mensal básica

| Recurso | Estimativa mensal |
|---|---|
| EC2 `t3.micro` | US$ 7,59 |
| EBS `gp3` – 8 GB | US$ 0,64 |
| IPv4 público | US$ 3,65 |
| **Total aproximado** | **US$ 11,88 / mês** |

Chama atenção que o endereço IPv4 público responde por **31% do custo total** — mais do que o armazenamento e quase metade do custo da computação. É um item frequentemente ignorado em estimativas.

### 18.5 Custo proporcional ao período do laboratório

Considerando uma sessão de 4 horas:

| Recurso | Cálculo | Custo |
|---|---|---|
| EC2 `t3.micro` | 0,0104 × 4 | US$ 0,042 |
| EBS gp3 8 GB | 0,64 × (4 ÷ 730) | US$ 0,004 |
| IPv4 público | 0,005 × 4 | US$ 0,020 |
| **Total da sessão** | | **≈ US$ 0,07** |

Sobre o orçamento de US$ 50 do Learner Lab, uma sessão consome cerca de **0,13%** — margem confortável, desde que os recursos não fiquem esquecidos em execução.

### 18.6 Free Tier e créditos promocionais

A conta do Learner Lab opera sob crédito educacional de **US$ 50**, e não sob o Free Tier convencional. A instância `t3.micro` é elegível ao Free Tier em contas comuns (750 h/mês nos primeiros 12 meses), mas neste ambiente o consumo é debitado do crédito. Esgotado o orçamento, **o acesso ao ambiente e todo o trabalho são perdidos** — o que torna o acompanhamento do gasto uma exigência prática, não apenas conceitual.

### 18.7 Escolha do sistema operacional como decisão de custo

O tipo de instância define o custo de computação, mas a **licença do sistema operacional** é cobrada por cima dele. Preços observados no console para `t3.micro` em `us-east-1`:

| Sistema operacional | USD/hora | Diferença sobre Linux |
|---|---|---|
| **Linux / Ubuntu** | **0,0104** | — (escolhido) |
| SUSE Linux | 0,0104 | 0% |
| Ubuntu Pro | 0,0139 | +33% |
| Windows | 0,0196 | +88% |
| Red Hat Enterprise Linux | 0,0392 | +277% |

Optou-se pelo **Ubuntu Server padrão**, sem custo de licença. A variante **Ubuntu Pro**, oferecida no mesmo seletor de AMI, acrescentaria 33% ao custo de computação em troca de suporte estendido da Canonical — irrelevante para um laboratório cuja instância vive algumas horas. É um exemplo de custo silencioso: a opção fica a um clique de distância na mesma tela, sem alerta, e só aparece na fatura.

Vale registrar que a **versão** do Ubuntu não altera o preço: 24.04 e 26.04 custam o mesmo. O que precifica é a licença, não o release.

### 18.8 Right-sizing

O dimensionamento partiu da carga real: um servidor web estático com acesso esporádico. `t3.micro` (2 vCPU, 1 GiB) atende com folga. Subir para `t3.small` dobraria o custo de computação sem qualquer ganho perceptível — o erro clássico de superdimensionar "por garantia". Em produção, o right-sizing é contínuo: mede-se a utilização real no CloudWatch e reduz-se o tipo quando a instância opera cronicamente ociosa.

### 18.9 Instâncias burstable e créditos de CPU

A família `t3` é **burstable**: entrega um baseline de CPU (10% por vCPU no `t3.micro`) e acumula créditos quando opera abaixo dele, gastando-os em picos.

O console da AWS propõe **`Ilimitado` (unlimited) como padrão** nesta tela, acompanhado apenas da nota "Cobranças adicionais aplicáveis". A opção foi alterada explicitamente para **`Padrão` (standard)**. Em modo `unlimited`, esgotados os créditos, a AWS mantém o desempenho e **cobra as horas excedentes** — gerando custo silencioso e imprevisível. Em modo `standard`, o desempenho é limitado ao baseline e o custo permanece previsível. Para um laboratório com orçamento fixo, previsibilidade vale mais do que pico de desempenho.

### 18.10 Recursos ociosos

O principal vetor de desperdício em nuvem não é o preço unitário: é o recurso esquecido ligado.

| Recurso | Comportamento quando ocioso |
|---|---|
| Instância EC2 parada | Não gera custo de computação |
| Volume EBS anexado a instância parada | **Continua sendo cobrado integralmente** |
| Elastic IP não associado | **Continua sendo cobrado** |
| Snapshots antigos | Custo acumulativo, frequentemente esquecido |

Prática adotada: `stop` durante intervalos de trabalho e `terminate` ao concluir a atividade, com `DeleteOnTermination = true` no volume raiz, garantindo que o disco não sobreviva à instância.

### 18.11 Monitoramento financeiro

No Learner Lab, o consumo é acompanhado pelo indicador de orçamento do próprio painel do laboratório. Em uma conta AWS convencional, as ferramentas equivalentes seriam **AWS Budgets** (com alerta por e-mail em limiares percentuais), **Cost Explorer** (análise histórica e por tag) e **Cost Anomaly Detection** (identificação automática de desvios).

O princípio de FinOps aplicável: custo é responsabilidade de quem provisiona, e não de um setor financeiro que descobre o gasto no fechamento do mês.

### 18.12 Tags para gestão de custos

Foram aplicadas as etiquetas `Name`, `Projeto`, `Ambiente`, `Disciplina`, `Owner` e `Provisionamento`. Sem tags, o relatório de custos mostra apenas "EC2 – US$ X" sem indicar a que iniciativa ou responsável o gasto pertence. Com tags, o Cost Explorer permite agrupar despesas por projeto, ambiente ou responsável — pré-requisito para qualquer política de alocação ou *showback*.

Etiquetagem é decisão de provisionamento: aplicar tags retroativamente em um parque já existente é trabalhoso e costuma ficar incompleto.

### 18.13 Síntese da análise FinOps

| Princípio | Aplicação neste laboratório |
|---|---|
| Visibilidade | Estimativa de custo calculada antes do provisionamento |
| Otimização | Right-sizing (`t3.micro`), gp3 em vez de gp2, modo `standard` de créditos |
| Governança | Etiquetagem completa desde a criação |
| Responsabilidade | `stop` nos intervalos e `terminate` ao final; `DeleteOnTermination` no volume |
| Previsibilidade | Recusa do modo `unlimited`, que geraria cobrança variável não anunciada |

---

## 19. Conclusão

A instância `web-atividade01` foi provisionada com sucesso na região `us-east-1`, atingiu estado `Running` com os dois *status checks* aprovados e permaneceu acessível pela Internet no endereço `http://32.196.226.209`, servindo uma página gerada pela própria máquina a partir do serviço de metadados da EC2 — o que comprova objetivamente o funcionamento da infraestrutura.

O laboratório aplicou boas práticas em duas frentes distintas. Na **instanciação**: imagem oficial com suporte de longo prazo, dimensionamento pela carga real, exposição de rede restrita ao mínimo necessário, autenticação por chave assimétrica dedicada, criptografia do volume habilitada no momento em que ainda era possível, IMDSv2 obrigatório e etiquetagem completa para fins de governança. Na **pós-instalação**: atualização integral do sistema, correções de segurança automatizadas, firewall de host somado ao Security Group, endurecimento do SSH, proteção contra força bruta e redução da superfície exposta pelo servidor web.

Duas decisões merecem destaque por serem escolhas deliberadas contra o caminho padrão. A primeira foi **restringir a porta 22 ao endereço do administrador** em vez de aceitar a sugestão de `0.0.0.0/0` oferecida pelo console — a diferença entre uma máquina que recebe tentativas de invasão automatizadas em minutos e uma que não recebe nenhuma. A segunda foi **automatizar todo o provisionamento via `cloud-init`**, transformando um roteiro manual sujeito a esquecimento em código reproduzível e auditável.

A análise de custos revelou um dado contraintuitivo: o endereço IPv4 público representa 31% do custo mensal da solução, superando o armazenamento. É o tipo de item que passa despercebido em estimativas feitas por intuição e que só aparece quando o custo é calculado item a item — exatamente a visibilidade que a disciplina de FinOps se propõe a estabelecer.

O ambiente resultante é adequado ao escopo de um laboratório. As lacunas que o separam de um ambiente produtivo — ausência de HTTPS, SSH exposto, instância em sub-rede pública, ausência de backup e de alta disponibilidade — foram identificadas e documentadas na seção 15, com os respectivos encaminhamentos.

---

## Anexos

| Arquivo | Descrição |
|---|---|
| [`user-data.sh`](user-data.sh) | Script de provisionamento executado pelo cloud-init no primeiro boot |
| [`criar-ec2.sh`](criar-ec2.sh) | Provisionamento equivalente via AWS CLI (infraestrutura como código) |
| [`coletar-evidencias.sh`](coletar-evidencias.sh) | Coletor automatizado das evidências técnicas |
| [`GUIA.md`](GUIA.md) | Roteiro de execução do laboratório |
| `evidencias/` | Saída bruta das verificações técnicas |
| `img/` | Capturas de tela do procedimento |
