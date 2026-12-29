#!/bin/bash

set -euo pipefail

# Java ignores the system CA bundle, so the Step root must go into the JVM truststore.
# Delete first: the Step CA is regenerated when its volume is reset, and a stale entry
# under the same alias would make the import fail.
keytool -delete -cacerts -storepass changeit -alias openproject-dev-step-ca >/dev/null 2>&1 || true
keytool -importcert -cacerts -storepass changeit -noprompt \
  -alias openproject-dev-step-ca \
  -file /tls/root_ca.crt

XWIKI_CFG=/usr/local/tomcat/webapps/ROOT/WEB-INF/xwiki.cfg

set_cfg() {
  if grep -q "^#\? \?$1=" "${XWIKI_CFG}"; then
    sed -i "s~^#\? \?$1=.*~$1=$2~" "${XWIKI_CFG}"
  else
    echo "$1=$2" >> "${XWIKI_CFG}"
  fi
}

# superadmin lets xwiki-setup install extensions before any user exists.
set_cfg xwiki.superadminpassword "${XWIKI_SUPERADMIN_PASSWORD}"
# XWiki is only reachable through Traefik, which terminates TLS.
set_cfg xwiki.url.protocol https

exec docker-entrypoint.sh "$@"
