#!/bin/bash
# Publish DANE TLSA records (3 1 1: DANE-EE, SPKI, SHA-256) for Prosody's XMPP ports
# through the Cloudflare API.
#
# Usage:
#   update-tlsa.sh [--dry-run] [cert.pem ...]
#
# Makes the TLSA RRset of every record name contain exactly the SPKI hashes of the
# given certificates: missing hashes are added, other 3 1 1 hashes are removed.
# For a key rollover, pass the currently served cert AND the new one first, deploy
# the new cert once that is visible in DNS, then call again with only the new cert
# (scripts/cert-deploy.sh does this).
# Without a certificate argument it publishes /etc/prosody/certs/xmpp.is.crt only.
# --dry-run only reads the records and prints what would change.
set -euo pipefail

CF_CREDENTIALS="/root/.secrets/certbot/cloudflare.ini"
CF_ZONE_ID="b41331eb15ef71702fee8e7c795950b1"
DOMAIN="xmpp.is"
RECORD_NAMES=("_5222._tcp.prosody" "_5223._tcp.prosody" "_5269._tcp.prosody" "_5270._tcp.prosody")
USAGE=3
SELECTOR=1
MATCHING_TYPE=1
TTL=60
API="https://api.cloudflare.com/client/v4/zones/${CF_ZONE_ID}/dns_records"

DRY_RUN=0
if [ "${1:-}" = "--dry-run" ]; then
  DRY_RUN=1
  shift
fi
[ $# -gt 0 ] || set -- /etc/prosody/certs/xmpp.is.crt

spki_hash() {
  openssl x509 -in "$1" -noout -pubkey | openssl pkey -pubin -outform DER \
    | openssl dgst -sha256 -r | awk '{print tolower($1)}'
}

WANT=()
for cert in "$@"; do
  h=$(spki_hash "$cert") || { echo "Cannot read certificate: $cert" >&2; exit 1; }
  [[ $h =~ ^[0-9a-f]{64}$ ]] || { echo "Unexpected SPKI hash for $cert: $h" >&2; exit 1; }
  WANT+=("$h")
done
mapfile -t WANT < <(printf '%s\n' "${WANT[@]}" | sort -u)
echo "TLSA ${USAGE} ${SELECTOR} ${MATCHING_TYPE} hashes to publish: ${WANT[*]}"

CF_API_TOKEN=$(awk -F ' *= *' '/dns_cloudflare_api_token/ {print $2}' "$CF_CREDENTIALS")
[ -n "$CF_API_TOKEN" ] || { echo "No Cloudflare API token in $CF_CREDENTIALS" >&2; exit 1; }

# cf METHOD URL [JSON]: call the API, print the response, fail unless success == true
cf() {
  local args=(-sS -X "$1" "$2" -H "Authorization: Bearer ${CF_API_TOKEN}" -H "Content-Type: application/json")
  [ $# -ge 3 ] && args+=(--data "$3")
  local out
  out=$(curl "${args[@]}") || { echo "Cloudflare API $1 request failed" >&2; return 1; }
  if ! jq -e '.success == true' >/dev/null 2>&1 <<<"$out"; then
    echo "Cloudflare API $1 error: $(jq -c '.errors' <<<"$out" 2>/dev/null)" >&2
    return 1
  fi
  printf '%s' "$out"
}

contains() { # contains NEEDLE ITEM...
  local n=$1 i
  shift
  for i in "$@"; do [ "$i" = "$n" ] && return 0; done
  return 1
}

for name in "${RECORD_NAMES[@]}"; do
  fqdn="${name}.${DOMAIN}"
  records=$(cf GET "${API}?type=TLSA&name=${fqdn}&per_page=100")

  # Existing 3 1 1 records as "id<TAB>hash"; records with other parameters are left alone
  mapfile -t have < <(jq -r --argjson u "$USAGE" --argjson s "$SELECTOR" --argjson m "$MATCHING_TYPE" \
    '.result[] | select(.data.usage == $u and .data.selector == $s and .data.matching_type == $m)
     | "\(.id)\t\(.data.certificate | ascii_downcase | gsub("[^0-9a-f]"; ""))"' <<<"$records")
  have_hashes=()
  for row in "${have[@]}"; do have_hashes+=("${row#*$'\t'}"); done

  # Add first, so the RRset is never empty
  for h in "${WANT[@]}"; do
    if contains "$h" "${have_hashes[@]}"; then
      echo "$fqdn: keep $h"
    elif [ "$DRY_RUN" = 1 ]; then
      echo "$fqdn: would add $h"
    else
      data=$(jq -cn --arg n "$fqdn" --argjson t "$TTL" --argjson u "$USAGE" --argjson s "$SELECTOR" \
        --argjson m "$MATCHING_TYPE" --arg c "$h" \
        '{type: "TLSA", name: $n, ttl: $t, data: {usage: $u, selector: $s, matching_type: $m, certificate: $c}}')
      cf POST "$API" "$data" >/dev/null
      echo "$fqdn: added $h"
    fi
  done

  for row in "${have[@]}"; do
    id=${row%%$'\t'*}
    h=${row#*$'\t'}
    contains "$h" "${WANT[@]}" && continue
    if [ "$DRY_RUN" = 1 ]; then
      echo "$fqdn: would remove $h"
    else
      cf DELETE "${API}/${id}" >/dev/null
      echo "$fqdn: removed $h"
    fi
  done
done
