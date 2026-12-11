#!/bin/bash
# certbot deploy hook for the xmpp.is certificate.
# Installed to /etc/letsencrypt/renewal-hooks/deploy/ by scripts/sync.sh (run it through scripts/update.sh).
#
# Rolls a renewed certificate into Prosody and nginx without breaking DANE:
#   1. If the key changed, publish TLSA for the key Prosody serves now AND the new key.
#   2. Wait until public resolvers return the new hash, then 2x TTL for cached RRsets.
#   3. Import into Prosody (prosodyctl reloads it) and reload nginx.
#   4. Prune the TLSA records to the new key only.
# If the new TLSA never shows up, nothing is deployed: the old certificate keeps
# serving with a matching TLSA, and the hook exits non-zero so certbot reports it.
set -euo pipefail

GIT_DIR="/home/user/git"
UPDATE_TLSA="${GIT_DIR}/xmpp.is/scripts/update-tlsa.sh"
LINEAGE="${RENEWED_LINEAGE:-/etc/letsencrypt/live/xmpp.is}"
SERVED="/etc/prosody/certs/xmpp.is.crt"
TLSA_TTL=60
CHECK_NAME="_5222._tcp.prosody.xmpp.is"
RESOLVERS=(1.1.1.1 8.8.8.8 9.9.9.9)
WAIT_LIMIT=600

if [ "$(basename "$LINEAGE")" != "xmpp.is" ]; then
  echo "Not the xmpp.is lineage ($LINEAGE), skipping"
  exit 0
fi

spki_hash() {
  openssl x509 -in "$1" -noout -pubkey | openssl pkey -pubin -outform DER \
    | openssl dgst -sha256 -r | awk '{print tolower($1)}'
}

NEW_HASH=$(spki_hash "${LINEAGE}/cert.pem")

if [ -f "$SERVED" ] && [ "$(spki_hash "$SERVED")" != "$NEW_HASH" ]; then
  echo "Key changed: publishing TLSA for the current and the new key"
  bash "$UPDATE_TLSA" "$SERVED" "${LINEAGE}/cert.pem"

  deadline=$((SECONDS + WAIT_LIMIT))
  for r in "${RESOLVERS[@]}"; do
    until dig +short +time=3 +tries=1 TLSA "$CHECK_NAME" @"$r" | tr -d ' ' | tr 'A-F' 'a-f' | grep -q "$NEW_HASH"; do
      if [ "$SECONDS" -ge "$deadline" ]; then
        echo "New TLSA not visible at $r after ${WAIT_LIMIT}s: NOT deploying. The old certificate stays in use and its TLSA is still published." >&2
        exit 1
      fi
      sleep 10
    done
  done
  echo "New TLSA visible; waiting $((TLSA_TTL * 2 + 30))s for cached RRsets to expire"
  sleep $((TLSA_TTL * 2 + 30))
fi

/usr/bin/prosodyctl --root cert import xmpp.is "$(dirname "$LINEAGE")"
/bin/systemctl reload nginx

if [ "$(spki_hash "$SERVED")" = "$NEW_HASH" ]; then
  bash "$UPDATE_TLSA" "$SERVED"
else
  echo "Prosody's certificate does not match the renewed one; leaving all TLSA hashes published" >&2
  exit 1
fi
