#!/bin/bash

set -euo pipefail

DEVCONTAINER_DIR="$( cd -- $( dirname -- "${BASH_SOURCE[0]}") && pwd)"

OPENPROJECT_SSRF_PROTECTION_IP_ALLOWLIST=""
for NAME in traefik keycloak hocuspocus squashtm s3 s3console xwiki; do
  set +e
  HOST=$(getent ahosts "${NAME}.${OPENPROJECT_DOCKER_DEV_TLD:-localhost}" | cut -f 1 -d ' ' | uniq)
  if [ -n "${HOST}" ]; then
    OPENPROJECT_SSRF_PROTECTION_IP_ALLOWLIST="${HOST}
${OPENPROJECT_SSRF_PROTECTION_IP_ALLOWLIST}"
  fi
  set -e
done
export OPENPROJECT_SSRF_PROTECTION_IP_ALLOWLIST="$(echo "${OPENPROJECT_SSRF_PROTECTION_IP_ALLOWLIST}" | sort | uniq)"

set +e
TRAEFIK_HOST=$(getent hosts traefik.${OPENPROJECT_DOCKER_DEV_TLD:-localhost} 2>/dev/null | cut -f 1 -d ' ')
set -e
if [ -z "${TRAEFIK_HOST}" -o "${TRAEFIK_HOST}" = "::1" -o "${TRAEFIK_HOST}" = "127.0.0.1" ]; then
  export OPENPROJECT_CLI_PROXY="http://openproject.${OPENPROJECT_DOCKER_DEV_TLD:-localhost}:4200"
  export PROTOCOL=http
  export USER_PORT=":3000"
  export OPENPROJECT_COLLABORATIVE__EDITING__HOCUSPOCUS__URL="ws://hocuspocus.${OPENPROJECT_DOCKER_DEV_TLD:-localhost}:1234"
  export OPENPROJECT_COLLABORATIVE__EDITING__HOCUSPOCUS__SECRET="${OPENPROJECT_COLLABORATIVE__EDITING__HOCUSPOCUS__SECRET:-secret12345}"
  export OPENPROJECT_HOST__NAME="openproject.${OPENPROJECT_DOCKER_DEV_TLD:-localhost}:3000"
else
  export OPENPROJECT_CLI_PROXY="https://openproject.${OPENPROJECT_DOCKER_DEV_TLD:-localhost}"
  export OPENPROJECT_HTTPS=true
  export PROTOCOL=https
  export USER_PORT=""
  export OPENPROJECT_COLLABORATIVE__EDITING__HOCUSPOCUS__URL="wss://hocuspocus.${OPENPROJECT_DOCKER_DEV_TLD:-localhost}"
  export OPENPROJECT_COLLABORATIVE__EDITING__HOCUSPOCUS__SECRET="${OPENPROJECT_COLLABORATIVE__EDITING__HOCUSPOCUS__SECRET:-secret12345}"
  export OPENPROJECT_HOST__NAME="openproject.${OPENPROJECT_DOCKER_DEV_TLD:-localhost}"
fi

set +e
# Look up the "clamav" container so we can connect it directly.
CLAMAV_HOST=$(getent hosts clamav 2>/dev/null | cut -f 1 -d ' ')
set -e
if [ -n "${CLAMAV_HOST}" ]; then
  export OPENPROJECT_ANTIVIRUS__SCAN__MODE=clamav_host
  export OPENPROJECT_ANTIVIRUS__SCAN__TARGET="clamav:3310"
fi

source "${DEVCONTAINER_DIR}/services/xwiki/openproject-env.sh"

if [ -f "${DEVCONTAINER_DIR}/start.user.sh" ]; then
  source "${DEVCONTAINER_DIR}/start.user.sh"
fi
mkdir -p "${DEVCONTAINER_DIR}/logs"

# tmp/ outlives the container, so a server killed with it leaves its pid file
# behind, and Rails refuses to start while the file exists.
SERVER_PID_FILE="${DEVCONTAINER_DIR}/../tmp/pids/server.pid"
if [ -f "${SERVER_PID_FILE}" ] &&
  ! grep -qaE "puma|rails" "/proc/$(cat "${SERVER_PID_FILE}")/cmdline" 2>/dev/null; then
  rm -f "${SERVER_PID_FILE}"
fi

screen -L -Logfile "${DEVCONTAINER_DIR}/logs/backend.log" -dmS backend bundle exec rails server -u puma -b 0.0.0.0
screen -L -Logfile "${DEVCONTAINER_DIR}/logs/frontend.log" -dmS frontend npm run serve
screen -L -Logfile "${DEVCONTAINER_DIR}/logs/worker.log" -dmS worker bundle exec good_job start

cat <<EOF

                                  ╭──────────╮
                                  │          │
                                  │  ╭────╮  │
                                  │  │    │  │
                                  │  │    │  │
                      ╭───────────┘  └────╯  │
                      │                      │
                      │  ╭───────────────────╯
                      │  │   ┌──┐ ┌──┐
                      │  │   │  │ │  │
                      │  │   │  │ ╰──╯
                      │  ╰───╯  │
                      │         │
                      ╰─────────╯

                      OpenProject Dev Container
==========================================================================

You can then open OpenProject in your browser:

    ${PROTOCOL}://openproject.${OPENPROJECT_DOCKER_DEV_TLD:-localhost}${USER_PORT}

You will get a certificate warning on this host, that is normal.

If you need to see the backend, frontend or worker logs, enter:

  screen -x backend
  screen -x frontend
  screen -x worker

You can exit the screen with Ctrl+A+D.

The frontend and backend builds may still need a few minutes, please be
patient.

Happy coding!
EOF
