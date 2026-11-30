#!/bin/bash

set -euo pipefail


OPENPROJECT_SSRF_PROTECTION_IP_ALLOWLIST=""
for NAME in traefik keycloak hocuspocus squashtm s3 s3console; do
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
if [ "${TRAEFIK_HOST}" = "::1" -o "${TRAEFIK_HOST}" = "127.0.0.1" ]; then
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

if [[ " ${PROFILES:-} " == *" s3 "* ]]; then
  export OPENPROJECT_ATTACHMENTS__STORAGE=fog
  export OPENPROJECT_DIRECT__UPLOADS=true
  export OPENPROJECT_FOG_DIRECTORY="${RUSTFS_BUCKET:-openproject}"
  export OPENPROJECT_FOG_CREDENTIALS_PROVIDER=AWS
  export OPENPROJECT_FOG_CREDENTIALS_AWS__ACCESS__KEY__ID="${RUSTFS_ACCESS_KEY:-admin}"
  export OPENPROJECT_FOG_CREDENTIALS_AWS__SECRET__ACCESS__KEY="${RUSTFS_SECRET_KEY:-openproject}"
  export OPENPROJECT_FOG_CREDENTIALS_REGION=us-east-1
  export OPENPROJECT_FOG_CREDENTIALS_HOST="s3.${OPENPROJECT_DOCKER_DEV_TLD:-localhost}"
  export OPENPROJECT_FOG_CREDENTIALS_ENDPOINT="https://s3.${OPENPROJECT_DOCKER_DEV_TLD:-localhost}"
  export OPENPROJECT_FOG_CREDENTIALS_PATH__STYLE=true
  export OPENPROJECT_REMOTE__STORAGE__UPLOAD__HOST="s3.${OPENPROJECT_DOCKER_DEV_TLD:-localhost}"
  export OPENPROJECT_REMOTE__STORAGE__DOWNLOAD__HOST="s3.${OPENPROJECT_DOCKER_DEV_TLD:-localhost}"
fi

screen -dmS backend bundle exec rails server -u puma -b 0.0.0.0
screen -dmS frontend npm run serve
screen -dmS worker bundle exec good_job start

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
