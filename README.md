# Ambiente de Rede Isolada

## Visão geral

Laboratório reproduzível para comunicação entre cliente e servidor
através de um gateway/firewall, em redes Docker isoladas. O ambiente demonstra
HTTP em texto claro, roteamento, filtragem de tráfego e captura de pacotes.
TLS e autenticação (Basic Auth) estão documentados nas seções dos Módulos 2 e 3.

## Pré-requisitos

- Docker Engine com suporte a containers Linux e Docker Compose v2.
- Daemon Docker iniciado e acessível pelo usuário. Verifique com `docker info`
  e `docker compose version`.
- Linux ou WSL2 usando o backend Linux do Docker.
- Wireshark para abrir e analisar visualmente `captures/lab.pcap` (opcional para
  subir e testar o ambiente).
- Permissão do Docker para `NET_ADMIN` no gateway e servidor, e `NET_RAW` no
  cliente e monitor.

Se `docker info` retornar erro de permissão, use `sudo` nos comandos Docker ou
configure o acesso do usuário ao daemon e abra uma nova sessão. A associação ao
grupo `docker` concede privilégios equivalentes aos de administrador. Pode ser
necessário reiniciar o terminal ou máquina virtual para a incorporação ao grupo.

Na primeira execução, o daemon precisa acessar os registries Docker e os
repositórios de pacotes para baixar imagens e dependências. Em execução, os
containers ficam nas redes `internal: true`, sem acesso externo.

## Topologia

![Diagrama da topologia](docs/topologia.png)

Versão vetorial: [topologia.svg](docs/topologia.svg).

| Container | Função | Rede | Endereço |
| --- | --- | --- | --- |
| `client` | Requisições HTTP e testes | `lan_clientes` | `10.10.1.10` |
| `gateway` | Roteamento, IP forwarding e nftables | `lan_clientes`, `dmz` | `10.10.1.254`, `10.10.2.254` |
| `server` | Servidor HTTP Nginx | `dmz` | `10.10.2.10` |
| `monitor` | Captura com tcpdump no namespace do gateway | Namespace do `gateway` | Compartilhado |

As redes são `lan_clientes` (`10.10.1.0/24`) e `dmz` (`10.10.2.0/24`), ambas
internas. No cliente, `server` resolve para `10.10.1.254`; o gateway aplica DNAT
para o servidor e SNAT para permitir o retorno. O firewall permite que o cliente
abra conexões com o servidor somente nas portas TCP 80 e 443 (veja o Módulo 4).
O monitor grava em `captures/lab.pcap`.

## Obter o repositório

```sh
git clone https://github.com/KamilySAC/Trabalho3_Seguranca.git
cd Trabalho3_Seguranca
```

## Subir e derrubar

Na raiz do repositório, suba os quatro serviços:

```sh
./scripts/up.sh
```

O script constrói as imagens, inicia os containers em segundo plano e mostra
seu estado. Também cria `captures/` e `certs/` se ainda não existirem; `certs/`
fica vazia e reservada aos módulos futuros. Para parar os containers e remover
as redes criadas pelo Compose:

```sh
./scripts/down.sh
```

Para remover também volumes Compose, capturas e arquivos gerados em
`certs/out/`, execute:

```sh
./scripts/clean.sh
```

**Atenção:** `clean.sh` apaga permanentemente as capturas e arquivos gerados
nesses diretórios.

## Experimentos

### Topologia e firewall

Com o ambiente iniciado por `./scripts/up.sh`, faça uma requisição através do
cliente:

```sh
docker compose -f docker-compose.yaml exec client curl -i http://server/
```

Execute o teste automatizado de comunicação HTTP e isolamento:

```sh
docker compose -f docker-compose.yaml exec client python3 /app/tests/integration.py
```

Consulte as regras do gateway:

```sh
docker compose -f docker-compose.yaml exec gateway nft list ruleset
```

Para analisar a captura no Wireshark, abra `captures/lab.pcap`. Como alternativa,
use o tcpdump já instalado no monitor:

```sh
docker compose -f docker-compose.yaml exec monitor \
  tcpdump -nn -A -r /captures/lab.pcap 'tcp port 80'
```

### Serviço HTTP em texto claro

O formulário usa somente credenciais fictícias. O envio HTTP não é criptografado;
não use senhas reais neste experimento.

Faça um GET da página inicial e um POST do formulário a partir do cliente:

```sh
docker compose -f docker-compose.yaml exec client curl -i http://server/
docker compose -f docker-compose.yaml exec client curl -i \
  -H 'Content-Type: application/x-www-form-urlencoded' \
  --data 'username=aluno&password=senha123' http://server/login
```

O access log do Nginx inclui o corpo do POST para demonstrar que as credenciais
fictícias podem ser lidas por um observador da rede:

```sh
docker compose -f docker-compose.yaml logs server
```

Procure no log `username=aluno&password=senha123`.

### Captura e análise HTTP

A captura oficial do Módulo 1 está em `evidencias/modulo1/http_claro.pcap`.
Não sobrescreva nem renomeie esse arquivo: ele é a referência para a comparação
HTTP × HTTPS. A captura automática do monitor grava em `captures/lab.pcap`.

Para criar uma captura de reprodução sem tocar no arquivo oficial, inicie o
ambiente e execute em um terminal:

```sh
docker compose -f docker-compose.yaml exec monitor \
  tcpdump -i any -s 0 -U -w /captures/http_claro_reproducao.pcap 'tcp port 80'
```

Enquanto o comando captura, faça o GET e POST da seção anterior em outro
terminal. Interrompa o tcpdump com `Ctrl+C`. Abra a captura oficial no Wireshark,
use `http.request.method == POST` para localizar o formulário e selecione
**Analyze → Follow → TCP Stream** para acompanhar a requisição e a resposta.
As imagens e a análise da evidência estão em `evidencias/modulo1/`.

## Estrutura do repositório

```text
.
├── docker-compose.yaml
├── docker/                 # Dockerfiles do servidor e ferramentas
├── docs/                   # Diagrama da topologia
├── auth/                   # Usuários, htpasswd e chave HMAC de laboratório (Módulo 3)
├── certs/                  # Script de geração de certificados (gen-certs.sh)
├── evidencias/             # Evidências aprovadas dos módulos
├── firewall/               # Regras do gateway
│   ├── firewall.sh
│   ├── ulogd.conf
│   └── POLITICAS.md
├── nginx/                  # Configuração, páginas, snippet de autenticação e endpoint
├── scripts/                # Subida, parada, limpeza, rotas, testes e demonstração HMAC
├── tests/                  # Testes de integração
├── README.md
└── CONTRIBUTING.md
```

## Solução de problemas

- **`docker info` retorna `permission denied`:** verifique o acesso ao daemon;
  use `sudo` ou entre no grupo `docker` e abra uma nova sessão.
- **O gateway ou servidor não fica saudável:** consulte
  `docker compose -f docker-compose.yaml logs gateway server` e confira se o
  Docker suporta as capacidades de rede necessárias.
- **O `curl` expira:** confira `docker compose -f docker-compose.yaml ps`, a
  resolução com `docker compose -f docker-compose.yaml exec client getent hosts
  server` e as regras com `docker compose -f docker-compose.yaml exec gateway
  nft list ruleset`.
- **A captura está vazia:** confirme que `monitor` está em execução, faça uma
  nova requisição HTTP e leia o arquivo em `captures/lab.pcap`.
- **O primeiro build não baixa imagens ou pacotes:** confirme que o daemon
  Docker tem acesso à internet e aos registries/repositórios necessários.

### Módulo 2: certificados

Os certificados são gerados por script e não ficam versionados (`certs/out/` está no `.gitignore`):

    ./certs/gen-certs.sh          # gera CA + certificado do servidor
    ./certs/gen-certs.sh --force  # regenera tudo

**Decisão:** CA de laboratório (`Lab CA`) assinando o certificado do servidor, em vez de
certificado autoassinado. Assim é possível demonstrar a cadeia de confiança e o erro de
validação quando o cliente não possui a CA.

| Item | CA | Servidor |
|---|---|---|
| Algoritmo da chave | RSA 4096 | RSA 2048 |
| Assinatura | SHA-256 | SHA-256 |
| Validade | 10 anos | 1 ano |
| Identidade | CN=Lab CA | CN=servidor, SAN: servidor, localhost, 10.10.2.10 |

Arquivos em `certs/out/`: `ca.crt` (distribuir aos clientes), `ca.key` (privada, não compartilhar),
`server.crt`, `server.key` e `server-fullchain.crt` (usado no Nginx).

### Módulo 2: HTTPS

O servidor atende HTTP (80) e HTTPS (443). Os certificados são gerados por
`certs/gen-certs.sh`, chamado automaticamente pelo `scripts/up.sh`.

    ./scripts/test_https.sh    # valida HTTPS, rejeição sem CA e HTTP ainda ativo

| Item | Configuração |
|---|---|
| Protocolos | TLS 1.2 e TLS 1.3 |
| Cifras (TLS 1.2) | ECDHE-RSA com AES-GCM e ChaCha20-Poly1305 |
| Certificado | `server-fullchain.crt` (servidor + CA de laboratório) |
| Validação no cliente | `curl --cacert /certs/ca.crt https://server/` |

### Módulo 3: autenticação

A área `/admin` é protegida por **HTTP Basic Auth** no Nginx (`nginx/auth.conf`,
incluído nos servidores das portas 80 e 443). A rota `/` continua pública.
Os usuários de teste (`alice` e `bob`) são fictícios e ficam em `auth/users.env`;
`auth/gen-htpasswd.sh`, chamado por `scripts/up.sh`, gera `auth/out/htpasswd`
somente com hashes (apr1), e esse arquivo não é versionado. Para usar outras
senhas, exporte `LAB_PASS_1`/`LAB_PASS_2` antes de `./scripts/up.sh`.

    ./scripts/test_auth.sh    # cenários de autenticação em HTTP e HTTPS

| Cenário | Esperado |
|---|---|
| `/` sem credencial | 200 |
| `/admin/` sem credencial | 401 |
| `/admin/` com senha incorreta ou usuário inexistente | 401 |
| `/admin/` com credencial correta (`alice`, `bob`) | 200 |

O script repete os cenários por HTTP e por HTTPS e grava as evidências em
`evidencias/modulo3/`: `auth_testes.txt` (comando, resposta HTTP e veredito) e
`log_nginx_auth.txt` (linhas do access log de cada cenário, com `user=`).

**Limitação do Basic Auth sobre HTTP:** a credencial segue no cabeçalho
`Authorization: Basic <base64(usuário:senha)>`, e Base64 é apenas codificação,
não criptografia. O final do script captura o tráfego no monitor e mostra o
cabeçalho legível e decodificável na porta 80 e ausente na porta 443, ligando
este módulo aos Módulos 1 e 2.

### Módulo 3: integridade com HMAC

`scripts/hmac_demo.py` gera e verifica tags **HMAC-SHA256**, com comparação em
tempo constante. A chave é lida de `LAB_HMAC_KEY`; o valor fictício de
laboratório está em `auth/hmac.env`. Os testes rodam fora do Docker e precisam
apenas de `python3` e `openssl`:

    ./scripts/test_hmac.sh    # mensagem íntegra, mensagem alterada e hash × HMAC

Para usar o script diretamente:

    source auth/hmac.env
    tag=$(python3 scripts/hmac_demo.py generate 'transfer=100;to=bob')
    python3 scripts/hmac_demo.py verify 'transfer=100;to=bob' "$tag"    # aceita
    python3 scripts/hmac_demo.py verify 'transfer=900;to=bob' "$tag"    # rejeita

| Cenário | Esperado |
|---|---|
| Mensagem íntegra com a tag original | aceita |
| Um caractere alterado, com a tag original | rejeitada |
| SHA-256 sem chave recalculado pelo atacante | aceita (fraqueza demonstrada) |
| HMAC forjado com outra chave | rejeitada |

As evidências ficam em `evidencias/modulo3/`: `hmac_antes.txt`,
`hmac_depois.txt` e a análise em `analise_integridade.md`, que também discute
limitações como a distribuição segura da chave.

### Módulo 4: firewall e controle de acesso

O gateway aplica as regras nftables de `firewall/firewall.sh` ao subir, com
política padrão `DROP` nas cadeias `input` e `forward`. As políticas, a tabela de
regras com justificativas e as limitações estão em
[firewall/POLITICAS.md](firewall/POLITICAS.md).

Os pacotes descartados são registrados pelo `ulogd2`, configurado em
`firewall/ulogd.conf` (o arquivo precisa terminar com uma quebra de linha). É
necessário que o kernel usado pelo Docker suporte NFLOG. Para consultar os
bloqueios:

    docker compose -f docker-compose.yaml exec gateway cat /var/log/firewall-drops.log

Com o ambiente em execução:

    ./scripts/test_firewall.sh    # conexões permitidas e bloqueadas

| Cenário | Esperado |
|---|---|
| HTTP (80) e HTTPS (443) do cliente ao servidor | permitido |
| TCP 22, 23 e 8081 do cliente ao servidor | bloqueado |
| Ping do cliente ao servidor | sem resposta |
| TCP 22 do servidor ao gateway | bloqueado |

O teste abre serviços temporários nas portas bloqueadas, que encerram após dois
minutos; aguarde esse intervalo antes de repetir. A área `/admin` só é verificada
se `auth/users.env` existir.

As evidências ficam em `evidencias/modulo4/`. O teste gera
`firewall_testes.txt`, `firewall_captura.txt`, `firewall_regras.txt` e
`logs_bloqueio.txt`. A tabela de regras está em `tabela_regras.md`, e os
resultados, em `testes_conexoes.md`.