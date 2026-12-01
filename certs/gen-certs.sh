#!/usr/bin/env bash
# Gera a CA de laboratório e o certificado do servidor (Módulo 2).
# Uso: ./gen-certs.sh [--force]
set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")"

OUT_DIR="out"
SERVER_CN="server"
SERVER_IP="10.10.2.10"
CA_DAYS=3650
SERVER_DAYS=365
SUBJ_BASE="/C=BR/O=Laboratorio Seguranca Computacional"

if [[ -f "$OUT_DIR/server.crt" && "${1:-}" != "--force" ]]; then
    echo "Certificados já existem em certs/$OUT_DIR/. Use --force para regenerar."
    exit 0
fi

rm -rf "$OUT_DIR"
mkdir -p "$OUT_DIR"

echo "[1/4] Gerando a CA de laboratório (RSA 4096, SHA-256)..."
openssl genrsa -out "$OUT_DIR/ca.key" 4096 2>/dev/null
openssl req -x509 -new -nodes -sha256 -days "$CA_DAYS" \
    -key "$OUT_DIR/ca.key" \
    -subj "$SUBJ_BASE/CN=Lab CA" \
    -addext "basicConstraints=critical,CA:TRUE" \
    -addext "keyUsage=critical,keyCertSign,cRLSign" \
    -out "$OUT_DIR/ca.crt"

echo "[2/4] Gerando chave privada e CSR do servidor (RSA 2048)..."
openssl genrsa -out "$OUT_DIR/server.key" 2048 2>/dev/null
openssl req -new -sha256 \
    -key "$OUT_DIR/server.key" \
    -subj "$SUBJ_BASE/CN=$SERVER_CN" \
    -out "$OUT_DIR/server.csr"

echo "[3/4] Assinando o certificado do servidor com a CA..."
cat > "$OUT_DIR/server.ext" <<EOF
basicConstraints = critical, CA:FALSE
keyUsage = critical, digitalSignature, keyEncipherment
extendedKeyUsage = serverAuth
subjectAltName = DNS:$SERVER_CN, DNS:servidor, DNS:localhost, IP:$SERVER_IP, IP:10.10.1.254
EOF

openssl x509 -req -sha256 -days "$SERVER_DAYS" \
    -in "$OUT_DIR/server.csr" \
    -CA "$OUT_DIR/ca.crt" -CAkey "$OUT_DIR/ca.key" -CAcreateserial \
    -extfile "$OUT_DIR/server.ext" \
    -out "$OUT_DIR/server.crt" 2>/dev/null

# Cadeia completa (servidor + CA), usada no ssl_certificate do Nginx
cat "$OUT_DIR/server.crt" "$OUT_DIR/ca.crt" > "$OUT_DIR/server-fullchain.crt"

rm -f "$OUT_DIR/server.csr" "$OUT_DIR/server.ext" "$OUT_DIR/ca.srl"
chmod 600 "$OUT_DIR/ca.key" "$OUT_DIR/server.key"
chmod 644 "$OUT_DIR/ca.crt" "$OUT_DIR/server.crt" "$OUT_DIR/server-fullchain.crt"

echo "[4/4] Verificando o certificado..."
openssl verify -CAfile "$OUT_DIR/ca.crt" "$OUT_DIR/server.crt"
echo
openssl x509 -in "$OUT_DIR/server.crt" -noout \
    -subject -issuer -dates -ext subjectAltName
echo
echo "Arquivos gerados em certs/$OUT_DIR/:"
ls -1 "$OUT_DIR"