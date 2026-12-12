# Sourced by update.sh (db:seed creates the provider) and start.sh (marks it as configured from env).
# Keep the credentials in sync with setup.sh, which configures the XWiki side.

XWIKI_DEV_HOST="xwiki.${OPENPROJECT_DOCKER_DEV_TLD:-localhost}"
XWIKI_DEV_IP="$(getent hosts "${XWIKI_DEV_HOST}" 2>/dev/null | cut -f 1 -d ' ' || true)"

# Without Traefik, *.localhost falls back to loopback, and XWiki is only reachable through Traefik.
if getent hosts xwiki >/dev/null 2>&1 && [ -n "${XWIKI_DEV_IP}" ] && [ "${XWIKI_DEV_IP}" != "::1" ] && [ "${XWIKI_DEV_IP}" != "127.0.0.1" ]; then
  export OPENPROJECT_WIKI__PROVIDERS="$(cat <<JSON
[{
  "type": "xwiki",
  "name": "XWiki",
  "url": "https://${XWIKI_DEV_HOST}",
  "openproject_oauth": { "client_id": "xwiki", "client_secret": "xwiki-dev-secret" },
  "xwiki_oauth": { "client_id": "openproject", "client_secret": "openproject-dev-secret" }
}]
JSON
)"
fi
unset XWIKI_DEV_HOST XWIKI_DEV_IP
