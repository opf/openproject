#!/bin/bash

set -euo pipefail

export OPENPROJECT_HOST__NAME=openproject.${OPENPROJECT_DOCKER_DEV_TLD:-localhost}

OPENPROJECT_SSRF_PROTECTION_IP_ALLOWLIST=""
for NAME in traefik keycloak hocuspocus squashtm s3 s3console; do
  OPENPROJECT_SSRF_PROTECTION_IP_ALLOWLIST="$(getent ahosts "${NAME}.${OPENPROJECT_DOCKER_DEV_TLD:-localhost}" | cut -f 1 -d ' ' | uniq)
${OPENPROJECT_SSRF_PROTECTION_IP_ALLOWLIST}"
done
OPENPROJECT_SSRF_PROTECTION_IP_ALLOWLIST="$(echo "${OPENPROJECT_SSRF_PROTECTION_IP_ALLOWLIST}" | sort | uniq)"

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

    https://openproject.localhost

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
