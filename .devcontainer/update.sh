#!/bin/bash

set -euo pipefail

DEVCONTAINER_DIR="$( cd -- $( dirname -- "${BASH_SOURCE[0]}") && pwd)"

cd "${DEVCONTAINER_DIR}/.."

for SCREEN in backend frontend worker; do
  screen -S "${SCREEN}" -X quit 2>/dev/null || true
done
screen -wipe >/dev/null 2>&1 || true

sudo mkdir -p "/home/${USER}/openproject/tmp"
sudo chown "${USER}:${USER}" "/home/${USER}/openproject/tmp"
sudo chmod 0777 "/home/${USER}/openproject/tmp"

cat >"/home/${USER}/openproject/config/database.yml" <<EOF
development:
  adapter: postgresql
  url: ${OPENPROJECT_DB_URL}
  encoding: unicode
  pool: 20

test:
  adapter: postgresql
  url: ${OPENPROJECT_TEST_DB_URL}<%= ENV["TEST_ENV_NUMBER"] %>
  encoding: unicode
  pool: 20
EOF

source "${DEVCONTAINER_DIR}/services/xwiki/openproject-env.sh"

export MAKE
MAKE="make --jobs $(nproc)"

bundle install --jobs "$(nproc)"

# node_modules lives in the repo mount and survives branch switches; only
# reinstall when the lockfile changed
NPM_MARKER="/home/${USER}/.op-devcontainer-npm"
NPM_HASH="$(sha256sum frontend/package-lock.json | cut -d' ' -f1)"
if [ "$(cat "${NPM_MARKER}" 2>/dev/null)" != "${NPM_HASH}" ]; then
  (cd frontend && npm ci)
  echo "${NPM_HASH}" > "${NPM_MARKER}"
fi

# db:prepare fails when the database carries migrations this branch does not
# know (renumbered, squashed, or a newer release branch) - rebuild from scratch
if ! bundle exec rake db:prepare; then
  echo "WARNING: database is not in a sane state (branch switch?); recreating it from scratch, local development data is lost"
  bin/recreate-database
fi
# seed only when the database came up empty, never over existing data
if [ "$(psql "${OPENPROJECT_DB_URL}" -tAc 'SELECT count(*) FROM users' 2>/dev/null || echo 1)" = "0" ]; then
  bundle exec rake db:seed
fi
bundle exec rake db:test:prepare

bundle exec rake openproject:plugins:register_frontend
bundle exec rake assets:export_locales

bundle exec rake tmp:clear

# postStartCommand starts the screens on the very first run; "devcontainer up
# --prebuild" stops before it, so later runs (branch switches) restart them here
RAN_MARKER="/home/${USER}/.op-devcontainer-ran"
if [ -e "${RAN_MARKER}" ]; then
  "${DEVCONTAINER_DIR}/start.sh"
fi
touch "${RAN_MARKER}"

if [ -f "${DEVCONTAINER_DIR}/update.user.sh" ]; then
  ${DEVCONTAINER_DIR}/update.user.sh
fi
