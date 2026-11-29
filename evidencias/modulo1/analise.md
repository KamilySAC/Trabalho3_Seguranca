# Análise do tráfego HTTP em texto claro

## Arquivo analisado

- Captura: `http_claro.pcap`
- Cliente: `10.10.1.10`
- Endereço HTTP anunciado ao cliente: `server` (`10.10.1.254`)
- Servidor após DNAT: `10.10.2.10:80`
- Filtro de exibição: `http.request.method == POST`
- Follow TCP Stream: stream 2, fluxo cliente → gateway

## Informações observadas

No frame 45, o cliente envia `POST /login HTTP/1.1`. Os cabeçalhos decodificados
incluem:

- `Host: server`
- `User-Agent: curl/7.88.1`
- `Accept: */*`
- `Content-Type: application/x-www-form-urlencoded`
- `Content-Length: 32`

O corpo do formulário aparece sem criptografia:

```text
username=aluno&password=senha123
```

O servidor responde com `HTTP/1.1 200 OK`, `Server: nginx/1.31.10` e
`Content-Type: text/plain; charset=utf-8`. A imagem `print_headers.png` mostra o
pacote selecionado e os campos do formulário decodificados pelo Wireshark.

O monitor captura o pacote nas duas interfaces do gateway. Por isso, o POST
também aparece no frame 46 depois do SNAT, como `10.10.2.254` → `10.10.2.10`;
é a mesma requisição observada no outro segmento, não um segundo login.

## O que um observador passivo pode obter

Um observador com acesso ao segmento de rede pode ler o método e caminho da
requisição, os cabeçalhos, os endereços IP e portas, os horários e o conteúdo do
formulário, incluindo usuário e senha fictícios. Também pode ler a resposta
HTTP. Como a comunicação não usa TLS, esses dados não têm confidencialidade em
trânsito.

As credenciais desta demonstração são apenas `aluno` e `senha123`; o endpoint
confirma o recebimento, mas não autentica nem armazena as credenciais. Nunca use
senhas reais neste experimento.

## Evidências

![Cabeçalhos HTTP e campos fictícios decodificados no Wireshark](print_headers.png)

Figura 1. O painel de detalhes mostra `POST /login`, `Host`, `User-Agent`,
`Content-Type`, comprimento do corpo e os campos de usuário e senha.

![Follow TCP Stream com requisição e resposta HTTP](print_follow_stream.png)

Figura 2. O fluxo TCP reconstitui o POST com as credenciais fictícias e a
resposta `HTTP/1.1 200 OK`, demonstrando que ambos os sentidos são legíveis.

![Lista de pacotes do stream TCP filtrado](print_packet_list.png)

Figura 3. O filtro `tcp.stream eq 2` agrupa o handshake, o POST do cliente e a
resposta HTTP 200 do servidor no mesmo fluxo.