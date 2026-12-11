#!/bin/bash
# Script that syncs all updated files to their corresponding directories.
# It also inserts the Prosody secrets (prosody-secrets.sh) right after copying
# the Prosody configs, because the repo's configs carry placeholders where the
# live files carry secrets. Exits non-zero if Prosody is left without its
# database password.

GIT_DIR="/home/user/git"
PROSODY_DATA_DIR="/var/lib/prosody"
ROOT_SCRIPTS_DIR="/root/scripts"

# Run chown-root.sh to force root ownership
bash "${GIT_DIR}"/xmpp.is/scripts/chown-root.sh

# Sync some scripts to /etc/letsencrypt/renewal-hooks and make executable
echo
echo "Syncing some scripts to /etc/letsencrypt/renewal-hooks/"
rsync -av "${GIT_DIR}"/xmpp.is/scripts/cert-deploy.sh /etc/letsencrypt/renewal-hooks/deploy/
rsync -av "${GIT_DIR}"/xmpp.is/scripts/cert-fingerprint.sh /etc/letsencrypt/renewal-hooks/post/
chmod +x /etc/letsencrypt/renewal-hooks/deploy/cert-deploy.sh
chmod +x /etc/letsencrypt/renewal-hooks/post/cert-fingerprint.sh
# update-tlsa.sh is no longer a hook of its own: cert-deploy.sh calls it from the repo,
# before and after deploying, so DANE stays valid. Remove the old standalone hook,
# which updated TLSA only after the new key was already being served.
rm -f /etc/letsencrypt/renewal-hooks/deploy/update-tlsa.sh

# Prosody config
echo
echo "Syncing Prosody configs"
rsync -av "${GIT_DIR}"/xmpp.is/etc/prosody/ /etc/prosody/

# The configs hold the database password and other secrets once they are
# inserted, so only root and the prosody group may read them (Debian's own
# default for prosody.cfg.lua). rsync -a copies the checkout's 644 mode on every
# sync, so this runs each time: before the secrets go in, and again after in case
# the secrets script replaced a file.
lock_prosody_configs() {
  chown root:prosody /etc/prosody/prosody.cfg.lua /etc/prosody/conf.d/*.cfg.lua
  chmod 640 /etc/prosody/prosody.cfg.lua /etc/prosody/conf.d/*.cfg.lua
}
lock_prosody_configs

# Prosody secrets. The copies above put the repo's placeholders
# (--INSERT_DB_PASSWORD--, --INSERT_SECRETS--) back in place of the secrets, so
# they go in again at once. A Prosody that starts without its database password
# cannot log in to PostgreSQL, and its retries fill every database slot (the
# 2026-12-10 outage, after a sync on 2026-12-05 that skipped this step). A reload
# hides that: it keeps the open database connection until the next restart.
SECRETS_SCRIPT="${ROOT_SCRIPTS_DIR}/prosody-secrets.sh"
SYNC_FAILED=0
echo
if [ -f "${SECRETS_SCRIPT}" ]; then
  echo "Inserting Prosody secrets"
  bash "${SECRETS_SCRIPT}"
  lock_prosody_configs
else
  echo "WARNING: ${SECRETS_SCRIPT} not found: the Prosody configs now hold placeholders, not secrets." >&2
fi
# Checked without printing anything: the sql block must have a password line.
if ! awk '/^[[:space:]]*sql[[:space:]]*=/{f=1} f{print} f&&/}/{exit}' /etc/prosody/prosody.cfg.lua \
    | grep -qE '^[[:space:]]*password[[:space:]]*='; then
  echo "ERROR: /etc/prosody/prosody.cfg.lua has no database password." >&2
  echo "       Do not restart Prosody until ${SECRETS_SCRIPT} has put it back." >&2
  SYNC_FAILED=1
fi
# A public host config the secrets script left as the repo has it still lacks
# its secrets (the onion host has none to insert).
for REPO_CFG in "${GIT_DIR}"/xmpp.is/etc/prosody/conf.d/*.cfg.lua; do
  case "${REPO_CFG}" in *.onion.cfg.lua) continue ;; esac
  grep -q -- '--INSERT_SECRETS--' "${REPO_CFG}" || continue
  if cmp -s "${REPO_CFG}" "/etc/prosody/conf.d/$(basename "${REPO_CFG}")"; then
    echo "WARNING: /etc/prosody/conf.d/$(basename "${REPO_CFG}") is identical to the repo copy: its secrets were not inserted." >&2
  fi
done

# Core Prosody files
#echo
#echo "Syncing core Prosody files"
#rsync -av "${GIT_DIR}"/xmpp.is/usr/lib/prosody/ /usr/lib/prosody/

# Tor config
echo
echo "Syncing Tor configs"
rsync -av "${GIT_DIR}"/xmpp.is/etc/tor/ /etc/tor/

# Apt config
echo
echo "Syncing Apt configs"
rsync -av "${GIT_DIR}"/xmpp.is/etc/apt/ /etc/apt/

# Logrotate
echo
echo "Syncing logrotate configs"
rsync -av "${GIT_DIR}"/xmpp.is/etc/logrotate.d/ /etc/logrotate.d/

# Webroot
echo
echo "Syncing /var/www/"
rsync -av "${GIT_DIR}"/xmpp.is/var/www/ /var/www/

# Mercurial
echo
echo "Syncing /etc/mercurial"
rsync -av "${GIT_DIR}"/xmpp.is/etc/mercurial/ /etc/mercurial/

# Prosody Modules
# Our own modules go into /etc/prosody/modules, which comes before the prosody-modules hg
# checkout in plugin_paths. Syncing them into the checkout itself modified files that hg
# tracks (so `hg update` could merge upstream changes into them) and copied .git along.
CUSTOM_MODULES_DIR="/etc/prosody/modules"

# prosody_web_registration_theme
echo
echo "Syncing prosody_web_registration_theme"
rsync -av --exclude .git "${GIT_DIR}"/prosody_web_registration_theme /etc/prosody/register-templates/

# mod_register_web
echo
echo "Syncing mod_register_web"
rsync -av --exclude .git "${GIT_DIR}"/mod_register_web/ "${CUSTOM_MODULES_DIR}"/mod_register_web/

# mod_web_password_reset
echo
echo "Syncing mod_web_password_reset"
rsync -av --exclude .git "${GIT_DIR}"/mod_web_password_reset/ "${CUSTOM_MODULES_DIR}"/mod_web_password_reset/

# mod_web_account_delete
echo
echo "Syncing mod_web_account_delete"
rsync -av --exclude .git "${GIT_DIR}"/mod_web_account_delete/ "${CUSTOM_MODULES_DIR}"/mod_web_account_delete/

# Cron
echo
echo "Syncing crontabs"
crontab -u root "${GIT_DIR}"/xmpp.is/var/spool/cron/crontabs/root
crontab -u user "${GIT_DIR}"/xmpp.is/var/spool/cron/crontabs/user

if [ "${SYNC_FAILED}" -ne 0 ]; then
  echo
  echo "sync.sh: finished WITH ERRORS (see above)." >&2
  exit 1
fi
