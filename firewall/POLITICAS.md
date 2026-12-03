# Políticas de firewall (Módulo 4)

## Cenário

Rede corporativa hipotética com estações internas (`lan_clientes`) e um servidor
de aplicação isolado em uma DMZ (`dmz`). Todo o tráfego entre as duas redes passa
pelo gateway, que filtra com nftables.

| Elemento | Endereço |
| --- | --- |
| LAN de clientes | `10.10.1.0/24` |
| Cliente | `10.10.1.10` |
| Gateway na LAN | `10.10.1.254` |
| Gateway na DMZ | `10.10.2.254` |
| Servidor | `10.10.2.10` |

## Critérios da aplicação

- A aplicação é um serviço web: HTTP (TCP 80) e HTTPS (TCP 443).
- A área autenticada (`/admin`) e o `/login` usam essas mesmas portas.
- O backend de login escuta somente em `127.0.0.1:8080`, dentro do servidor, e
  não precisa ser acessível pela rede.
- O HTTP permanece liberado apenas para comparar comunicação insegura e segura.
  Em produção, ele seria redirecionado para HTTPS ou desativado.

## Políticas

| ID | Política |
| --- | --- |
| P1 | Clientes internos acessam somente HTTP e HTTPS do servidor |
| P2 | Respostas de conexões autorizadas são permitidas |
| P3 | Qualquer outra porta do servidor (SSH, Telnet etc.) é bloqueada |
| P4 | ICMP echo (ping) entre as redes é bloqueado |
| P5 | O servidor não inicia conexões para a LAN |
| P6 | O gateway não oferece serviços à rede |
| P7 | O que não for explicitamente permitido é descartado |

## Tabela de regras de filtragem

A ordem importa: a primeira regra com decisão final (`accept` ou `drop`) que
corresponder ao pacote é aplicada.

| # | Cadeia | Origem | Destino | Protocolo/porta | Ação | Política | Justificativa |
| --- | --- | --- | --- | --- | --- | --- | --- |
| R1 | forward | qualquer | qualquer | conexões `established,related` | accept | P2 | Permitir o retorno do tráfego já autorizado |
| R2 | forward | `10.10.1.0/24` | `10.10.2.10` | TCP 80, nova | accept | P1 | Serviço HTTP da aplicação |
| R3 | forward | `10.10.1.0/24` | `10.10.2.10` | TCP 443, nova | accept | P1 | Serviço HTTPS da aplicação |
| R4 | forward | qualquer | qualquer | ICMP echo-request | drop | P4 | Dificultar o reconhecimento da rede |
| R5 | forward | `10.10.2.0/24` | `10.10.1.0/24` | qualquer, nova | drop | P5 | Impedir que um servidor comprometido alcance os clientes |
| R6 | forward | `10.10.1.0/24` | `10.10.2.0/24` | qualquer | drop | P3 | Menor privilégio: SSH, Telnet e demais portas |
| R7 | forward | qualquer | qualquer | qualquer | drop (política padrão) | P7 | Negar o que não foi previsto |
| R8 | input | qualquer | gateway | `established,related` | accept | P2 | Respostas a conexões do próprio gateway |
| R9 | input | loopback | gateway | qualquer | accept | P6 | Comunicação local do gateway |
| R10 | input | qualquer | gateway | qualquer | drop (política padrão) | P6 | Reduzir a superfície de ataque do gateway |
| R11 | output | gateway | qualquer | qualquer | accept (política padrão) | — | O gateway é um componente confiável do laboratório |

As regras R4, R5 e R6 produziriam o mesmo efeito que a política padrão. Elas são
explícitas para contabilizar e identificar separadamente cada tipo de bloqueio.

## Tradução de endereços (NAT)

O NAT não decide o que é permitido; ele ocorre junto da filtragem.

| # | Cadeia | Condição | Tradução |
| --- | --- | --- | --- |
| N1 | prerouting | LAN → `10.10.1.254`, qualquer protocolo e porta | DNAT para `10.10.2.10` |
| N2 | postrouting | LAN → `10.10.2.10`, TCP 80 ou 443 | SNAT para `10.10.2.254` |

Os clientes acessam o servidor pelo endereço publicado `10.10.1.254` (nome
`server`). A N1 traduz todo esse tráfego, e não só o das portas 80 e 443, para
que a decisão de permitir ou bloquear fique na cadeia `forward`: R2 e R3
liberam o serviço web, R4 descarta o ping e R6 descarta as demais portas. Como o
DNAT acontece antes da filtragem, essas regras usam o endereço real do
servidor.

Em consequência, a LAN não se comunica com o próprio gateway pelo endereço
`10.10.1.254`. A R10 vale para o tráfego destinado ao gateway que não é
traduzido, como o originado no servidor para `10.10.2.254`.

## Registro dos bloqueios

R4, R5, R6, R7 e R10 enviam cada pacote descartado ao grupo NFLOG 1. O `ulogd2`,
configurado em `firewall/ulogd.conf` e iniciado por `firewall/firewall.sh`,
grava uma linha por pacote em `/var/log/firewall-drops.log`, no gateway.

| Regra | Prefixo no log |
| --- | --- |
| R4 | `FW-DROP-ICMP:` |
| R5 | `FW-DROP-DMZ:` |
| R6 | `FW-DROP-LAN:` |
| R7 | `FW-DROP:` |
| R10 | `FW-DROP-IN:` |

Para consultar:

```sh
docker compose -f docker-compose.yaml exec gateway cat /var/log/firewall-drops.log
```

O arquivo é perdido quando o container é removido.

## Verificação

`scripts/test_firewall.sh` testa as conexões permitidas e bloqueadas e grava as
evidências em `evidencias/modulo4/`. O bloqueio é comprovado pelas linhas de log
de cada teste, pelos contadores das regras e pela captura de um pacote que entra
no gateway e não é encaminhado.

## Limitações

- **R5 não é comprovada por tráfego nesta topologia.** Nas redes Docker
  internas, pacotes enviados de uma sub-rede diretamente para a outra não
  chegaram ao gateway nos testes. A regra permanece como proteção adicional,
  caso o ambiente seja executado em uma rede sem esse isolamento.
- Pelo mesmo motivo, o acesso direto da LAN a `10.10.2.10` é barrado antes do
  gateway; o caminho testado é o do endereço publicado.
- A filtragem usa endereços IP e portas; não inspeciona o conteúdo da aplicação
  nem impede ataques que usem as portas permitidas.
- Não há limitação de taxa para as conexões em 80 e 443 nem para os registros de
  bloqueio.
- Tráfego entre máquinas da mesma rede não passa pelo gateway e não é filtrado.
- Endereços de origem podem ser falsificados dentro da própria sub-rede; as
  regras não autenticam o cliente.

## Aplicação e consulta

As regras são aplicadas por `firewall/firewall.sh` quando o gateway sobe. Para
consultá-las, com os contadores:

```sh
docker compose -f docker-compose.yaml exec gateway nft list ruleset
```