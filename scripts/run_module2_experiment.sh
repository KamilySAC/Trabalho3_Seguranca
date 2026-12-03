#!/usr/bin/env bash
# Experimento do Módulo 2: captura TLS, validação do certificado e comparação com HTTP.
# Rodar na raiz do repositório, com o ambiente de pé (./scripts/up.sh).
set -uo pipefail

project_root="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$project_root"

EVID="evidencias/modulo2"
PCAP_NAME="https_tls.pcap"
mkdir -p "$EVID" captures

client() { docker compose exec -T client "$@"; }

echo "[1/4] Iniciando a captura no monitor (tcp port 443, 10 s)..."
docker compose exec -T monitor timeout -s INT 10 \
    tcpdump -i any -s 0 -U -w "/captures/$PCAP_NAME" 'tcp port 443' 2>/dev/null &
cap_pid=$!
sleep 2

echo "[2/4] Gerando tráfego HTTPS..."
echo "  - GET em TLS 1.3 (negociação padrão)"
client curl -sS --cacert /certs/ca.crt -o /dev/null https://server/
echo "  - POST de login em TLS 1.3 (mesma requisição do Módulo 1)"
client curl -sS --cacert /certs/ca.crt -o /dev/null \
    -d 'username=aluno&password=senha123' https://server/login
echo "  - GET forçando TLS 1.2 (certificado visível no handshake)"
client curl -sS --cacert /certs/ca.crt --tlsv1.2 --tls-max 1.2 -o /dev/null https://server/

wait "$cap_pid" || true
cp "captures/$PCAP_NAME" "$EVID/$PCAP_NAME"
echo "  Captura salva em $EVID/$PCAP_NAME"

echo "[3/4] Validando o certificado..."
{
    echo "=== 1. curl com a CA de laboratório (esperado: sucesso) ==="
    client curl -sS --cacert /certs/ca.crt -o /dev/null \
        -w "HTTP %{http_code}, ssl_verify_result=%{ssl_verify_result}\n" https://server/ 2>&1
    echo
    echo "=== 2. curl sem a CA (esperado: erro de certificado não confiável) ==="
    client curl -sS -o /dev/null https://server/ 2>&1 || echo "(curl terminou com código $?)"
    echo
    echo "=== 3. openssl s_client em TLS 1.3 ==="
    client openssl s_client -connect server:443 -servername server \
        -CAfile /certs/ca.crt </dev/null 2>&1 \
        | grep -E "^ *[0-9] s:|^ *i:|sigalg|^New,|Verification|Verify return code"
    echo
    echo "=== 4. openssl s_client em TLS 1.2 ==="
    client openssl s_client -connect server:443 -servername server \
        -CAfile /certs/ca.crt -tls1_2 </dev/null 2>&1 \
        | grep -E "^ *[0-9] s:|^ *i:|sigalg|^New,|Verification|Verify return code"
    echo
    echo "=== 5. Dados do certificado do servidor ==="
    openssl x509 -in certs/out/server.crt -noout \
        -subject -issuer -dates -fingerprint -sha256 -ext subjectAltName
    echo
    echo "=== 6. Verificação da cadeia contra a CA ==="
    openssl verify -CAfile certs/out/ca.crt certs/out/server.crt
} | tee "$EVID/validacao_certificado.txt"

echo "[4/4] Comparando com a captura HTTP do Módulo 1..."
{
    echo "Busca pela senha de teste (senha123) nas capturas (linhas que contêm o texto):"
    printf "  HTTP  (evidencias/modulo1/http_claro.pcap): %s\n" \
        "$(grep -ac 'senha123' evidencias/modulo1/http_claro.pcap || true)"
    printf "  HTTPS (%s/%s): %s\n" "$EVID" "$PCAP_NAME" \
        "$(grep -ac 'senha123' "$EVID/$PCAP_NAME" || true)"
} | tee "$EVID/busca_texto_claro.txt"