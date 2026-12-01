#!/usr/bin/env bash
# Testes do Módulo 2 (HTTPS). Rodar na raiz do repositório, com o ambiente de pé.
set -uo pipefail

run() { docker compose exec -T client "$@"; }
fail=0

echo "[1] HTTPS com a CA de laboratório (esperado: 200 e verify=0)"
run curl -sS --cacert /certs/ca.crt -o /dev/null \
    -w "    HTTP %{http_code}, ssl_verify_result=%{ssl_verify_result}\n" \
    https://server/ || fail=1

echo "[2] POST de login por HTTPS (esperado: resposta do backend)"
run curl -sS --cacert /certs/ca.crt \
    -d 'username=aluno&password=senha123' https://server/login || fail=1
echo

echo "[3] HTTPS sem a CA (esperado: certificado rejeitado)"
if run curl -sS -o /dev/null https://server/ 2>/dev/null; then
    echo "    FALHA: o certificado foi aceito sem a CA"
    fail=1
else
    echo "    OK: certificado não confiável rejeitado"
fi

echo "[4] Versão do TLS, cifra e validação do certificado"
docker compose exec -T client openssl s_client \
    -connect server:443 -servername server -CAfile /certs/ca.crt \
    </dev/null 2>/dev/null | grep -E "^New,|Verify return code"

echo "[5] HTTP continua disponível (Módulo 1)"
run curl -sS -o /dev/null -w "    HTTP %{http_code}\n" http://server/ || fail=1

exit $fail