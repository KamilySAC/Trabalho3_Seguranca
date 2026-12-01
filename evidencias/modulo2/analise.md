# Módulo 2: análise do handshake TLS e comparação HTTP × HTTPS

## 1. Metodologia

Captura com `tcpdump -i any` no container `monitor` (rede do gateway), filtro `tcp port 443`,
gerada por `scripts/run_module2_experiment.sh`. O cliente fez três conexões: GET em TLS 1.3,
POST de login em TLS 1.3 (mesma requisição do Módulo 1) e GET forçado em TLS 1.2. Como a captura
usa `-i any` e há DNAT no gateway, cada pacote aparece nos dois lados (LAN e DMZ); a análise usa
apenas o lado do cliente (`ip.addr == 10.10.1.10`).

## 2. Handshake TLS

| Item | TLS 1.3 | TLS 1.2 |
|---|---|---|
| Versão negociada | <preencher> | <preencher> |
| Cipher suite | <preencher> | <preencher> |
| Mensagens vistas | ClientHello, ServerHello, <preencher> | ClientHello, ServerHello, Certificate, <preencher> |
| Certificado visível na captura? | Não: vai cifrado após o ServerHello | Sim (frame <preencher>) |
| Frame do ClientHello | <preencher> | <preencher> |

O ClientHello anuncia versões e cifras aceitas e o SNI (`server`). Em TLS 1.2 o servidor envia o
certificado em claro; em TLS 1.3 isso é cifrado, então a conexão em TLS 1.2 foi usada para mostrar o
certificado na captura. (Figura: `print_handshake.png`)

## 3. Certificado apresentado

| Campo | Valor observado |
|---|---|
| Subject (CN) | <preencher> |
| SAN | <preencher> |
| Emissor | <preencher> |
| Validade | <preencher> |
| Chave e assinatura | <preencher> |

(Figura: `print_certificado.png`; dados em `validacao_certificado.txt`)

## 4. Validação do certificado

- Com a CA de laboratório (`--cacert /certs/ca.crt`): <preencher: resultado e ssl_verify_result>
- Sem a CA: <preencher: mensagem de erro e código de saída do curl>
- `openssl s_client`: <preencher: Verify return code>

A CA é própria do laboratório e só é confiável porque o `ca.crt` foi entregue ao cliente. Sem ela,
o cliente corretamente rejeita o certificado.

## 5. Comparação HTTP × HTTPS

| Aspecto | HTTP (Módulo 1) | HTTPS (Módulo 2) |
|---|---|---|
| Porta | 80 | 443 |
| Cabeçalhos (`Host`, `User-Agent`, `Content-Type`) | Legíveis | Cifrados |
| Método e caminho (`POST /login`) | Legíveis | Cifrados |
| Corpo do POST (usuário e senha) | Legível (frame 45) | Cifrado (Application Data) |
| Resposta do servidor | Legível | Cifrada |
| `frame contains "senha123"` | <preencher: pacotes encontrados> | <preencher: 0 pacotes> |
| Autenticação do servidor | Nenhuma | Certificado validado pela CA |
| Integridade | Nenhuma | Registros TLS autenticados (AEAD) |
| O que ainda é observável | Tudo | IPs, portas, tamanhos e tempos, SNI, versão e cifras do TLS |

(Figuras: `print_dados_cifrados.png`, `busca_texto_claro.txt`)

## 4. Limitações

- O TLS protege o tráfego na rede, não o servidor: o Nginx descriptografa e registra o corpo do POST
  no próprio log.
- Metadados continuam visíveis a quem observa a rede (IPs, tamanhos, SNI).
- A confiança depende da CA: um cliente que ignore a validação (`curl -k`) fica exposto a
  interceptação ativa.
- A CA de laboratório não serve para produção; aqui a distribuição do `ca.crt` foi manual.

## 5. Conclusão

<preencher em 3 ou 4 linhas: o que a captura provou sobre confidencialidade, autenticação do
servidor e o que o HTTPS não resolve>