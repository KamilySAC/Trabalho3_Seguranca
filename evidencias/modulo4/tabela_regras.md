# Tabela de regras do firewall (Módulo 4)

Regras nftables aplicadas no gateway por `firewall/firewall.sh`. As políticas
P1 a P7 e as justificativas completas estão em
[POLITICAS.md](../../firewall/POLITICAS.md).

Endereços: LAN `10.10.1.0/24`, DMZ `10.10.2.0/24`, servidor `10.10.2.10` e
endereço publicado no gateway `10.10.1.254`.

## Filtragem

A política padrão das cadeias `input` e `forward` é `DROP`. A primeira regra com
decisão final que corresponder ao pacote é aplicada.

| ID | Cadeia | Origem | Destino | Protocolo/porta | Ação | Prefixo do log | Política | Justificativa |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| R1 | forward | qualquer | qualquer | `established,related` | accept | — | P2 | Retorno do tráfego autorizado |
| R2 | forward | LAN | servidor | TCP 80, nova | accept | — | P1 | Serviço HTTP |
| R3 | forward | LAN | servidor | TCP 443, nova | accept | — | P1 | Serviço HTTPS |
| R4 | forward | qualquer | qualquer | ICMP echo-request | drop | `FW-DROP-ICMP:` | P4 | Dificultar o reconhecimento |
| R5 | forward | DMZ | LAN | qualquer, nova | drop | `FW-DROP-DMZ:` | P5 | Proteger os clientes de um servidor comprometido |
| R6 | forward | LAN | DMZ | qualquer | drop | `FW-DROP-LAN:` | P3 | Menor privilégio |
| R7 | forward | qualquer | qualquer | qualquer | drop | `FW-DROP:` | P7 | Negar o que não foi previsto |
| R8 | input | qualquer | gateway | `established,related` | accept | — | P2 | Respostas a conexões do gateway |
| R9 | input | loopback | gateway | qualquer | accept | — | P6 | Comunicação local |
| R10 | input | qualquer | gateway | qualquer | drop | `FW-DROP-IN:` | P6 | Reduzir a superfície de ataque |

A cadeia `output` tem política `accept` (R11 em `POLITICAS.md`): o gateway é um
componente confiável do laboratório.

R7 e R10 são as últimas regras de suas cadeias e aplicam o mesmo `drop` da
política padrão, acrescentando contador e log.

## Tradução de endereços (NAT)

| ID | Cadeia | Condição | Tradução |
| --- | --- | --- | --- |
| N1 | prerouting | LAN → `10.10.1.254`, qualquer protocolo e porta | DNAT para o servidor |
| N2 | postrouting | LAN → servidor, TCP 80 ou 443 | SNAT para `10.10.2.254` |

## Cobertura dos testes

| Regra | Comprovação |
| --- | --- |
| R2, R3 | Respostas HTTP e HTTPS e contadores |
| R4 | Teste T5, com log e contador |
| R6 | Testes T1, T2 e T3, com log e contador |
| R10 | Teste T4, com log e contador |
| R5 | Não comprovada por tráfego nesta topologia |
| R1, R7, R8, R9 | Sem teste específico |

Os resultados estão em [testes_conexoes.md](testes_conexoes.md), e as regras
carregadas, com os contadores, em `firewall_regras.txt`.