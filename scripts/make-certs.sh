#!/bin/zsh
# Local CA + leaf cert for the HTTPS usage relay (chatgpt.com / 127.0.0.1).
# The CA must be trusted by the OS keychain AND passed to the app via
# CODEX_CA_CERTIFICATE / NODE_EXTRA_CA_CERTS / SSL_CERT_FILE (rust webpki rejects
# a self-signed leaf used as its own CA: CaUsedAsEndEntity).
set -e
DIR="$(cd "$(dirname "$0")" && pwd)/../tls"
mkdir -p "$DIR"
cd "$DIR"
openssl req -x509 -newkey rsa:2048 -nodes -keyout ca.key -out ca.pem -days 3650 \
  -subj '/CN=OCX Local CA' \
  -addext 'basicConstraints=critical,CA:TRUE' \
  -addext 'keyUsage=critical,keyCertSign,cRLSign' 2>/dev/null
openssl req -new -newkey rsa:2048 -nodes -keyout key.pem -out leaf.csr -subj '/CN=chatgpt.com' 2>/dev/null
printf 'subjectAltName=DNS:chatgpt.com,DNS:*.chatgpt.com,DNS:localhost,IP:127.0.0.1\nbasicConstraints=CA:FALSE\nkeyUsage=digitalSignature,keyEncipherment\nextendedKeyUsage=serverAuth\n' > ext.cnf
openssl x509 -req -in leaf.csr -CA ca.pem -CAkey ca.key -CAcreateserial -out cert.pem -days 3650 -extfile ext.cnf 2>/dev/null
openssl verify -CAfile ca.pem cert.pem
echo "Now trust ca.pem in your login keychain (Keychain Access -> Always Trust),"
echo "and launch the app with CODEX_CA_CERTIFICATE/NODE_EXTRA_CA_CERTS/SSL_CERT_FILE pointing at ca.pem."
