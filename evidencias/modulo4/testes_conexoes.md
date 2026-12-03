# Testes de conexões (Módulo 4)

Execução de `scripts/test_firewall.sh` em 03/12/2026, às 00:12 (horário de
Brasília): **34 verificações aprovadas e nenhuma reprovada**. Os registros do
gateway estão em UTC (três horas à frente).

Todos os testes e varreduras foram executados somente nas redes virtuais
isoladas do laboratório.

## Conexões permitidas

Origem: cliente (`10.10.1.10`). Destino: `server` (`10.10.1.254`, traduzido para
`10.10.2.10`). As regras de permissão não geram log; a evidência é a resposta e
o contador da regra.

| Conexão tentada | Esperado | Obtido | Regra |
| --- | --- | --- | --- |
| HTTP: página inicial | `200` | `200` | R2 |
| HTTP: `POST /login` | `200` | `200` | R2 |
| HTTP: `/admin/` sem credencial | `401` | `401` | R2 |
| HTTP: `/admin/` com credencial | `200` | `200` | R2 |
| HTTPS: página inicial | `200` | `200` | R3 |
| HTTPS: `POST /login` | `200` | `200` | R3 |
| HTTPS: `/admin/` sem credencial | `401` | `401` | R3 |
| HTTPS: `/admin/` com credencial | `200` | `200` | R3 |

O `401` é a resposta esperada da aplicação: a conexão passou pelo firewall e a
autenticação recusou o acesso.

## Serviços não autorizados em execução

Antes dos bloqueios, foram abertos de propósito serviços temporários no
servidor, e o próprio servidor confirmou que estavam disponíveis.

| Serviço | Verificação no servidor | Obtido |
| --- | --- | --- |
| TCP 22 (porta do SSH) | conexão aceita | `open` |
| TCP 23 (porta do Telnet) | conexão aceita | `open` |
| Serviço web extra, TCP 8081 | requisição HTTP | `200` |

Os serviços nas portas 22 e 23 apenas aceitam conexões; não são servidores SSH
ou Telnet.

## Conexões bloqueadas

| ID | Conexão tentada | Esperado | Obtido | Regra | Log correspondente |
| --- | --- | --- | --- | --- | --- |
| T1 | cliente → servidor, TCP 22 (`nc`) | bloqueada | tempo esgotado | R6 | `FW-DROP-LAN`, `DPT=22` |
| T2 | cliente → servidor, TCP 23 (`nc`) | bloqueada | tempo esgotado | R6 | `FW-DROP-LAN`, `DPT=23` |
| T3 | cliente → serviço web extra, TCP 8081 (`curl`) | bloqueada | tempo esgotado (`curl: (28)`) | R6 | `FW-DROP-LAN`, `DPT=8081` |
| T4 | servidor → gateway, TCP 22 | bloqueada | sem resposta | R10 | `FW-DROP-IN`, `DPT=22` |
| T5 | cliente → servidor, ping ICMP (`nmap`) | sem resposta | 0 hosts responderam | R4 | `FW-DROP-ICMP`, `TYPE=8` |

Uma linha de log de cada teste, abreviada (a íntegra está em
`logs_bloqueio.txt`):

```text
T1  03:13:02 FW-DROP-LAN:  IN=eth1 OUT=eth0 SRC=10.10.1.10 DST=10.10.2.10 PROTO=TCP DPT=22 SYN
T2  03:13:06 FW-DROP-LAN:  IN=eth1 OUT=eth0 SRC=10.10.1.10 DST=10.10.2.10 PROTO=TCP DPT=23 SYN
T3  03:13:10 FW-DROP-LAN:  IN=eth1 OUT=eth0 SRC=10.10.1.10 DST=10.10.2.10 PROTO=TCP DPT=8081 SYN
T4  03:13:15 FW-DROP-IN:   IN=eth0 OUT=     SRC=10.10.2.10 DST=10.10.2.254 PROTO=TCP DPT=22 SYN
T5  03:13:19 FW-DROP-ICMP: IN=eth1 OUT=eth0 SRC=10.10.1.10 DST=10.10.2.10 PROTO=ICMP TYPE=8
```

Em T1 a T4 há três linhas por tentativa, com cerca de um segundo de intervalo:
são retransmissões do `SYN`, pois o pacote é descartado sem resposta. O campo
`OUT` indica por onde o pacote sairia se fosse aceito, não que ele foi enviado.

## Varredura de portas

Comando executado no cliente:

```sh
nmap -Pn -n -p 22,23,80,443,8081 10.10.1.254
```

| Porta | Esperado | Obtido |
| --- | --- | --- |
| 22 | `filtered` | `filtered` |
| 23 | `filtered` | `filtered` |
| 80 | `open` | `open` |
| 443 | `open` | `open` |
| 8081 | `filtered` | `filtered` |

![Varredura com nmap a partir do cliente](print_nmap.png)

## Tráfego bloqueado no gateway

A captura de uma tentativa na porta 23 (`firewall_captura.txt`), feita pelo
monitor, mostra três pacotes `SYN` entrando no gateway (`In`) e nenhum saindo
para a DMZ (`Out`).

## Contadores das regras

| Regra | Função | Antes | Depois |
| --- | --- | --- | --- |
| R2 | permitir HTTP | 0 | 5 |
| R3 | permitir HTTPS | 0 | 5 |
| R4 | descartar ICMP echo | 0 | 2 |
| R6 | descartar demais portas | 0 | 18 |
| R10 | descartar tráfego ao gateway | 0 | 3 |

## Como os logs são gerados

O `log` comum do nftables vai para o log do kernel, que não é visível de dentro
do container. As regras de bloqueio enviam os pacotes ao grupo NFLOG 1, e o
`ulogd2` os grava em `/var/log/firewall-drops.log` no gateway. O arquivo é
perdido quando o container é removido; por isso o teste copia as linhas
relevantes para `logs_bloqueio.txt`.

## Dificuldades encontradas

- **Falsos positivos:** a primeira versão do teste acessava as portas bloqueadas
  direto em `10.10.2.10`. As conexões falhavam, mas os contadores ficavam em
  zero e a captura vinha vazia: os pacotes não chegavam ao gateway,
  provavelmente pelo isolamento das redes Docker internas. O teste passou a usar
  o endereço publicado, e o DNAT passou a incluir todo o tráfego destinado a ele.
- **Configuração do `ulogd`:** o serviço não iniciava quando o arquivo
  `ulogd.conf` terminava sem quebra de linha.

## Limitações

- A regra R5 (servidor para a LAN) não foi comprovada por tráfego nesta
  topologia.
- Não há limite de taxa para os registros: muitas tentativas bloqueadas fariam o
  arquivo de log crescer.
- A lista completa está em [POLITICAS.md](../../firewall/POLITICAS.md).

## Evidências relacionadas

- `logs_bloqueio.txt`: linhas de log de T1 a T5.
- `firewall_testes.txt`: saída completa do teste.
- `firewall_captura.txt`: captura da conexão bloqueada.
- `firewall_regras.txt`: regras e contadores após os testes.
- `tabela_regras.md`: tabela de regras.