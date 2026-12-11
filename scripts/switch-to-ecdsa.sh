#!/bin/bash
# One-time: reissue the xmpp.is certificate as ECDSA P-384 instead of RSA-4096.
# P-384 is the curve required by NSA CNSA (1.0 and 2.0's classical requirement).
# Run as root on the server AFTER scripts/update.sh has installed the DANE-safe
# cert-deploy.sh hook. certbot stores key_type = ecdsa in the renewal config,
# so later renewals stay ECDSA. Uses one Let's Encrypt issuance.
set -euo pipefail

GIT_DIR="/home/user/git"
LINEAGE="/etc/letsencrypt/live/xmpp.is"
HOOK_DIR="/etc/letsencrypt/renewal-hooks/deploy"

key_alg() { openssl x509 -in "$1" -noout -text | grep -m1 'Public Key Algorithm' | sed 's/.*: //'; }

if ! cmp -s "${GIT_DIR}/xmpp.is/scripts/cert-deploy.sh" "${HOOK_DIR}/cert-deploy.sh"; then
  echo "The installed deploy hook is not the DANE-safe version. Run scripts/update.sh first." >&2
  exit 1
fi
if [ -e "${HOOK_DIR}/update-tlsa.sh" ]; then
  echo "The old update-tlsa.sh deploy hook is still installed. Run scripts/update.sh first." >&2
  exit 1
fi

echo "Current certificate key: $(key_alg "${LINEAGE}/cert.pem")"
echo "Checking that the published TLSA matches the key Prosody serves (read-only):"
bash "${GIT_DIR}/xmpp.is/scripts/update-tlsa.sh" --dry-run /etc/prosody/certs/xmpp.is.crt

read -r -p "Reissue xmpp.is as ECDSA P-384 now? (y/N) " answer
[ "${answer,,}" = "y" ] || { echo "Nothing changed."; exit 0; }

# The deploy hook runs as part of this and handles the TLSA rollover (takes a few minutes)
certbot renew --cert-name xmpp.is --key-type ecdsa --elliptic-curve secp384r1 --force-renewal

echo "New certificate key: $(key_alg "${LINEAGE}/cert.pem")"
echo "Prosody now serves:   $(key_alg /etc/prosody/certs/xmpp.is.crt)"
