# Ambiente de Rede Isolada

Laboratório com cliente, servidor HTTP, gateway/firewall e monitor. TLS,
autenticação e integridade ficam nas respectivas issues seguintes.

Consulte [CONTRIBUTING.md](CONTRIBUTING.md) para as convenções do repositório.

## Arquitetura

![Diagrama da topologia](docs/topologia.png)

Versão vetorial: [topologia.svg](docs/topologia.svg).

```text
10.10.1.0/24 (lan_clientes, internal)             10.10.2.0/24 (dmz, internal)

  cliente .10 ──┐                                  ┌── servidor .10
                 └── gateway .254/.254 ────────────┘   HTTP :80
                      nftables, roteamento
                      monitor (tcpdump no namespace do gateway)
```

| Serviço | Função | Rede / endereço |
| --- | --- | --- |
| `cliente` | Cliente de testes com curl e Linux | `lan_clientes`, `10.10.1.10` |
| `gateway` | Roteamento, IP forwarding e firewall nftables | `lan_clientes`, `10.10.1.254`; `dmz`, `10.10.2.254` |
| `servidor` | Servidor HTTP Nginx | `dmz`, `10.10.2.10` |
| `monitor` | Captura de tráfego com tcpdump | Namespace de rede do `gateway` |

As duas redes bridge são `internal: true`, sem rota de saída para redes externas.
O cliente usa uma rota estática pela interface do gateway para alcançar a DMZ.
Para o teste HTTP, `server` resolve para `10.10.1.254`; o gateway aplica DNAT
para `10.10.2.10` e SNAT para `10.10.2.254`, permitindo o retorno pela DMZ.
`IP forwarding` fica habilitado e o firewall permite somente novas conexões
TCP na porta 80. O monitor compartilha o namespace do gateway e grava o tráfego
em `captures/lab.pcap`.

## Requisitos

- Docker Engine e Docker Compose v2.
- Docker precisa permitir `NET_ADMIN` e `NET_RAW`.
- Linux ou WSL2.

## Iniciar

```sh
docker compose -f docker-compose.yaml up --build -d
docker compose -f docker-compose.yaml ps
```

## Testar

```sh
docker compose -f docker-compose.yaml exec client curl -i http://server/
docker compose -f docker-compose.yaml exec client python3 /app/tests/integration.py
docker compose -f docker-compose.yaml exec gateway nft list ruleset
```

Verifique a captura com:

```sh
tcpdump -nn -A -r captures/lab.pcap 'tcp port 80'
```

## Encerrar

```sh
docker compose -f docker-compose.yaml down
```

A pasta `captures/` contém apenas artefatos locais e está no `.gitignore`.
