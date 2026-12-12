#!/bin/bash

set -euo pipefail

TLD="${OPENPROJECT_DOCKER_DEV_TLD:-localhost}"
OPENPROJECT_URL="https://openproject.${TLD}"

REST="http://xwiki:8080/rest"
WIKI_REST="${REST}/wikis/xwiki"
SUPERADMIN="superadmin:${XWIKI_SUPERADMIN_PASSWORD}"
ADMIN="Admin:${XWIKI_ADMIN_PASSWORD}"

# Keep in sync with openproject-env.sh, which configures the OpenProject side.
OPENPROJECT_OAUTH_CLIENT_ID=xwiki
OPENPROJECT_OAUTH_CLIENT_SECRET=xwiki-dev-secret
XWIKI_OAUTH_CLIENT_ID=openproject
XWIKI_OAUTH_CLIENT_SECRET=openproject-dev-secret

FLAVOR_ID=org.xwiki.platform:xwiki-platform-distribution-flavor-mainwiki
OIDC_PROVIDER_ID=org.xwiki.contrib.oidc:oidc-provider
OPENPROJECT_INTEGRATION_ID=com.xwiki.projectmanagement:project-management-openproject-ui

PAGE_ADMIN=spaces/XWiki/pages/Admin
PAGE_ADMIN_GROUP=spaces/XWiki/pages/XWikiAdminGroup
PAGE_PREFERENCES=spaces/XWiki/pages/XWikiPreferences
PAGE_HELP=spaces/Help/pages/WebHome
PAGE_OIDC_CLIENT_CLASS=spaces/XWiki/spaces/OIDC/spaces/Provider/pages/ClientClass
PAGE_OIDC_CLIENTS=spaces/XWiki/spaces/OIDC/spaces/Provider/pages/Clients
PAGE_CONNECTION_CLASS=spaces/OpenProject/spaces/Code/pages/OpenProjectConnectionClass
PAGE_CONNECTION=spaces/OpenProject/spaces/Code/spaces/OpenProjectConfigurations/pages/OpenProject

log() {
  echo "[xwiki-setup] $*"
}

xwiki_rest() {
  curl -sS --fail-with-body --user "${SUPERADMIN}" -H 'Accept: application/json' "$@"
}

page_exists() {
  [ "$(curl -sS -o /dev/null -w '%{http_code}' --user "${SUPERADMIN}" "${WIKI_REST}/$1")" = 200 ]
}

ensure_page() {
  if ! page_exists "$1"; then
    xwiki_rest -o /dev/null -X PUT -H 'Content-Type: application/xml' \
      --data "<page xmlns=\"http://www.xwiki.org\"><title>$2</title><content></content></page>" \
      "${WIKI_REST}/$1"
  fi
}

# Prints the number of the first object of class $2 on page $1 whose property $3 equals $4.
find_object() {
  local number value
  for number in $(xwiki_rest "${WIKI_REST}/$1/objects/$2" | jq -r '.objectSummaries[]?.number'); do
    value="$(xwiki_rest "${WIKI_REST}/$1/objects/$2/${number}" | jq -r --arg name "$3" '.properties[]? | select(.name == $name) | .value')"
    if [ "${value}" = "$4" ]; then
      echo "${number}"
      return
    fi
  done
}

# Creates or updates the object of class $2 on page $1 identified by property $3 = $4, setting the name=value pairs.
put_object() {
  local page=$1 class=$2 key=$3 key_value=$4 number body pair
  shift 4
  body="<object xmlns=\"http://www.xwiki.org\"><className>${class}</className>"
  for pair in "$@"; do
    body+="<property name=\"${pair%%=*}\"><value>${pair#*=}</value></property>"
  done
  body+="</object>"

  number="$(find_object "${page}" "${class}" "${key}" "${key_value}")"
  if [ -n "${number}" ]; then
    xwiki_rest -o /dev/null -X PUT -H 'Content-Type: application/xml' --data "${body}" \
      "${WIKI_REST}/${page}/objects/${class}/${number}"
  else
    xwiki_rest -o /dev/null -X POST -H 'Content-Type: application/xml' --data "${body}" \
      "${WIKI_REST}/${page}/objects"
  fi
}

# Installs extension $1 in version $2 on the main wiki, as the Admin user so that it becomes the author of the pages.
install_extension() {
  local id=$1 version=$2 job status state error
  job="$(date +%s)-${RANDOM}"

  log "Installing ${id} ${version}..."
  xwiki_rest -o /dev/null -X PUT -H 'Content-Type: application/xml' "${REST}/jobs?jobType=install&async=true" --data @- <<XML
<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<jobRequest xmlns="http://www.xwiki.org">
  <id><element>openproject-dev</element><element>install</element><element>${job}</element></id>
  <interactive>false</interactive>
  <remote>false</remote>
  <verbose>true</verbose>
  <property>
    <key>extensions</key>
    <value>
      <list xmlns="">
        <org.xwiki.extension.ExtensionId>
          <id>${id}</id>
          <version class="org.xwiki.extension.version.internal.DefaultVersion" serialization="custom">
            <org.xwiki.extension.version.internal.DefaultVersion><string>${version}</string></org.xwiki.extension.version.internal.DefaultVersion>
          </version>
        </org.xwiki.extension.ExtensionId>
      </list>
    </value>
  </property>
  <property>
    <key>rewriter</key>
    <value>
      <org.xwiki.extension.script.ScriptExtensionRewriter xmlns="">
        <installOnRootNamespace><string>webjar-node</string><string>webjar</string><string>jar</string></installOnRootNamespace>
      </org.xwiki.extension.script.ScriptExtensionRewriter>
    </value>
  </property>
  <property><key>rootModificationsAllowed</key><value><boolean xmlns="">true</boolean></value></property>
  <property>
    <key>extension.properties</key>
    <value><map xmlns=""><entry><string>user.reference</string><string>XWiki.Admin</string></entry></map></value>
  </property>
  <property>
    <key>user.reference</key>
    <value>
      <org.xwiki.model.reference.DocumentReference xmlns="">
        <name>Admin</name>
        <parent class="org.xwiki.model.reference.SpaceReference">
          <name>XWiki</name>
          <parent class="org.xwiki.model.reference.WikiReference"><name>xwiki</name><type>WIKI</type></parent>
          <type>SPACE</type>
        </parent>
        <type>DOCUMENT</type>
      </org.xwiki.model.reference.DocumentReference>
    </value>
  </property>
  <property><key>namespaces</key><value><list xmlns=""><string>wiki:xwiki</string></list></value></property>
</jobRequest>
XML

  for _ in $(seq 360); do
    sleep 5
    status="$(curl -sS --fail-with-body --user "${SUPERADMIN}" -H 'Accept: application/xml' \
      "${REST}/jobstatus/openproject-dev/install/${job}")"
    state="$(echo "${status}" | sed -n 's~.*<state>\([A-Z_]*\)</state>.*~\1~p')"
    case "${state}" in
      FINISHED)
        error="$(echo "${status}" | sed -n 's~.*<errorMessage>\(.*\)</errorMessage>.*~\1~p')"
        if [ -n "${error}" ]; then
          log "Installing ${id} failed: ${error}" >&2
          return 1
        fi
        log "Installed ${id} ${version}"
        return 0
        ;;
      RUNNING|NONE|"") ;;
      *)
        log "Unexpected state '${state}' while installing ${id}" >&2
        return 1
        ;;
    esac
  done
  log "Timed out installing ${id}" >&2
  return 1
}

save_connection() {
  curl -sS --fail-with-body -o /dev/null --user "${ADMIN}" -X PUT -H 'Content-Type: application/json' \
    --data "$(jq -n \
      --arg url "${OPENPROJECT_URL}" \
      --arg id "${OPENPROJECT_OAUTH_CLIENT_ID}" \
      --arg secret "${OPENPROJECT_OAUTH_CLIENT_SECRET}" \
      '{connectionName: "OpenProject", serverURL: $url, clientId: $id, clientSecret: $secret, accessMode: "USER_ACCOUNTS"}')" \
    "${WIKI_REST}/${PAGE_CONNECTION}/openproject/configurations"
}

#region Wait for XWiki

log "Waiting for XWiki..."
XWIKI_VERSION=""
for _ in $(seq 180); do
  XWIKI_VERSION="$(curl -sS -f -H 'Accept: application/json' "${REST}/" 2>/dev/null | jq -r '.version // empty' || true)"
  [ -n "${XWIKI_VERSION}" ] && break
  sleep 10
done
[ -n "${XWIKI_VERSION}" ] || { log "XWiki did not come up" >&2; exit 1; }
log "XWiki ${XWIKI_VERSION} is up"

#endregion

#region Admin user

ensure_page "${PAGE_ADMIN}" Admin
put_object "${PAGE_ADMIN}" XWiki.XWikiUsers first_name Admin \
  first_name=Admin last_name=OpenProject email=admin@example.com \
  "password=${XWIKI_ADMIN_PASSWORD}" active=1 email_checked=1
ensure_page "${PAGE_ADMIN_GROUP}" XWikiAdminGroup
put_object "${PAGE_ADMIN_GROUP}" XWiki.XWikiGroups member XWiki.Admin member=XWiki.Admin
ensure_page "${PAGE_PREFERENCES}" XWikiPreferences
put_object "${PAGE_PREFERENCES}" XWiki.XWikiGlobalRights users XWiki.Admin \
  users=XWiki.Admin levels=admin,programming allow=1
log "Admin user is set up"

#endregion

#region Extensions

page_exists "${PAGE_HELP}" || install_extension "${FLAVOR_ID}" "${XWIKI_VERSION}"
page_exists "${PAGE_OIDC_CLIENT_CLASS}" || install_extension "${OIDC_PROVIDER_ID}" "${XWIKI_OIDC_PROVIDER_VERSION}"
page_exists "${PAGE_CONNECTION_CLASS}" || install_extension "${OPENPROJECT_INTEGRATION_ID}" "${XWIKI_OPENPROJECT_INTEGRATION_VERSION}"

#endregion

#region OpenProject -> XWiki (XWiki as OIDC provider)

ensure_page "${PAGE_OIDC_CLIENTS}" Clients
put_object "${PAGE_OIDC_CLIENTS}" XWiki.OIDC.Provider.ClientClass id "${XWIKI_OAUTH_CLIENT_ID}" \
  "id=${XWIKI_OAUTH_CLIENT_ID}" \
  "secret=${XWIKI_OAUTH_CLIENT_SECRET}" \
  "redirectURIs=${OPENPROJECT_URL}/oauth_clients/${XWIKI_OAUTH_CLIENT_ID}/callback" \
  enabled=1
log "OIDC client for OpenProject is set up"

#endregion

#region XWiki -> OpenProject

save_connection
log "OpenProject connection is set up"

#endregion

#region OpenProject instance ID

# XWiki reads the OpenProject instance ID when the connection is saved. OpenProject usually starts after this script, so
# save the connection again once it answers.
TRAEFIK_IP="$(getent hosts traefik | awk '{ print $1; exit }' || true)"
[[ "${TRAEFIK_IP}" == *:* ]] && TRAEFIK_IP="[${TRAEFIK_IP}]"
log "Waiting for OpenProject to fetch its instance ID..."
for _ in $(seq 360); do
  STATUS="$(curl -sS -o /dev/null -w '%{http_code}' --resolve "openproject.${TLD}:443:${TRAEFIK_IP}" \
    "${OPENPROJECT_URL}/api/v3" 2>/dev/null || true)"
  if [[ "${STATUS}" == 2* || "${STATUS}" == 401 ]]; then
    save_connection
    log "OpenProject connection updated with the instance ID"
    exit 0
  fi
  sleep 10
done
log "OpenProject did not come up within an hour; re-save the connection in XWiki to fetch the instance ID"

#endregion
