# Ambiente de Rede com Políticas de Segurança

Laboratório reproduzível para comparar HTTP e HTTPS, testar autenticação e
integridade HMAC, aplicar filtragem de tráfego e capturar pacotes. É uma
demonstração didática: não use as credenciais, chaves ou certificados do
laboratório em produção.

Consulte [CONTRIBUTING.md](CONTRIBUTING.md) para as convenções do repositório.

## Arquitetura

![Diagrama da topologia](docs/topologia.png)

Versão vetorial: [topologia.svg](docs/topologia.svg).

```text
10.10.1.0/24 (lan_clientes, internal)             10.10.2.0/24 (dmz, internal)

  client .10 ──┐                                   ┌── server .10
               └── gateway .254/.254 ─────────────┘   HTTP :80 / HTTPS :443
                    nftables, roteamento                serviço de auditoria :9000
                    monitor (tcpdump no namespace do gateway)
```

| Serviço | Função | Rede / endereço |
| --- | --- | --- |
| `client` | Cliente de testes com curl, OpenSSL, nmap e netcat | `lan_clientes`, `10.10.1.10` |
| `gateway` | Roteamento entre redes e firewall nftables | `lan_clientes`, `10.10.1.254`; `dmz`, `10.10.2.254` |
| `server` | Aplicação HTTP/HTTPS e serviço de auditoria | `dmz`, `10.10.2.10` |
| `monitor` | Captura do tráfego que atravessa o gateway | Namespace de rede do `gateway` |

As duas redes bridge são `internal: true`, sem rota de saída para redes externas.
O cliente e o servidor instalam rotas estáticas pelo gateway. A política do
firewall permite apenas conexões TCP iniciadas pelo cliente para as portas 80 e
443 do servidor; os demais pacotes encaminhados são registrados e descartados.
O monitor captura tráfego com `tcpdump` no namespace de rede do gateway.

## Requisitos

- Docker Engine e Docker Compose v2.
- OpenSSL no host para gerar certificados.
- Docker precisa permitir as capacidades `NET_ADMIN` e `NET_RAW`.
- Linux ou WSL2 recomendado para consultar logs do firewall.

As imagens instalam as ferramentas necessárias durante o build. A rede isolada
aplica-se aos containers em execução.

## Iniciar e testar

Na raiz do repositório, gere o certificado de laboratório e suba os quatro
serviços:

```sh
sh ./scripts/generate-certs.sh
docker compose up --build -d
docker compose ps
```

Os certificados gerados são montados somente para leitura no cliente e no
servidor. O certificado do servidor inclui `server` no SAN. Não desative a
validação TLS (`-k`) no experimento de validação.

Faça as requisições a partir do cliente para garantir que atravessem o gateway:

```sh
docker compose exec client curl -i http://server/
docker compose exec client curl --cacert /run/certs/ca.crt https://server/
docker compose exec client curl -u aluno:rede-segura-2026 http://server/protected
docker compose exec client curl --cacert /run/certs/ca.crt \
  -u aluno:rede-segura-2026 https://server/protected
```

Para validar a topologia e executar a suíte de integração:

```sh
docker compose exec client ip route
docker compose exec server ip route
docker compose exec client python3 /app/tests/integration.py
docker compose exec gateway nft list ruleset
```

As credenciais e a chave HMAC acima são valores exclusivos do laboratório e
podem ser sobrescritos pelas variáveis `LAB_USER`, `LAB_PASSWORD` e
`LAB_HMAC_KEY` antes de iniciar os serviços. O endpoint `/protected` requer
autenticação HTTP Basic; no HTTP, o cabeçalho de autenticação fica visível na
captura. O HTTPS protege o conteúdo em trânsito.

## Integridade HMAC

O endpoint autenticado `POST /hmac` recebe JSON com `message` e `signature`. A
assinatura é o HMAC-SHA256 hexadecimal da mensagem, calculado com `LAB_HMAC_KEY`.
O serviço compara assinaturas em tempo constante e rejeita assinaturas
inválidas com HTTP 400. A chave compartilhada serve apenas para demonstração e
nunca é enviada na requisição.

```sh
MESSAGE='mensagem de laboratório'
SIGNATURE=$(printf %s "$MESSAGE" |
  openssl dgst -sha256 -hmac 'chave-laboratorio-nao-usar-em-producao' |
  awk '{print $NF}')
docker compose exec client curl -u aluno:rede-segura-2026 \
  -H 'Content-Type: application/json' \
  -d "{\"message\":\"$MESSAGE\",\"signature\":\"$SIGNATURE\"}" \
  http://server/hmac
```

Altere a mensagem sem recalcular a assinatura e repita a requisição para
demonstrar a detecção de alteração.

## Firewall, monitoramento e testes

O `monitor` inicia junto com o ambiente e grava a captura em
`captures/lab.pcap`. Abra-a no Wireshark ou use `tcpdump -nn -A -r
captures/lab.pcap` para verificar que requisições HTTP podem ser lidas e o
conteúdo HTTPS não. Analise também o ClientHello, a negociação TLS e o
certificado. Consulte `docker compose exec gateway nft list ruleset` para ver a
política e os contadores.

O servidor mantém a porta TCP 9000 como serviço de auditoria: o cliente pode
usá-la para demonstrar que uma conexão não autorizada é descartada pelo
firewall.

## Plano de trabalho da equipe (4 programadores)

| Responsável | Escopo | Prazo |
| --- | --- | --- |
| Programador 1 — Scrum Master/integração | Topologia, critérios de aceite, integração e acompanhamento do cronograma | 25/11–03/12 |
| Programador 2 — Rede e segurança | Compose, isolamento da rede, nftables e testes de portas permitidas/bloqueadas | 25/11–28/11 |
| Programador 3 — Aplicação | Serviço HTTP/HTTPS, certificado TLS, autenticação e testes de acesso | 26/11–29/11 |
| Programador 4 — Monitoramento | Captura tcpdump, análise HTTP/TLS e experimento HMAC | 26/11–30/11 |
| Toda a equipe | Integração e execução dos experimentos; corrigir pendências | 01/12 |
| Programadores 1 e 4 | Relatório técnico (até 10 páginas), evidências e conclusões | 01/12–02/12 |
| Toda a equipe | Ensaiar apresentação de 15 minutos e demonstração de pelo menos 3 experimentos | 02/12 |
| Toda a equipe | Entrega final e janela para perguntas (5 minutos) | 03/12 |

## Encerrar

```sh
docker compose down
```

Certificados e capturas são arquivos locais ignorados pelo Git. Remova-os
somente depois de guardar as evidências necessárias.
