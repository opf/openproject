#!/bin/bash

set -euo pipefail

DEVCONTAINER_DIR="$( cd -- $( dirname -- "${BASH_SOURCE[0]}") && pwd)"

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
bundle exec rake db:create db:migrate db:test:prepare
bundle exec rake db:seed
bundle exec rake openproject:plugins:register_frontend
bundle exec rake assets:export_locales

rm -rf "/home/${USER}/openproject/tmp/*"

cd "${DEVCONTAINER_DIR}/../frontend"
npm i
cd ${DEVCONTAINER_DIR}/../

if [ -f "${DEVCONTAINER_DIR}/update.user.sh" ]; then
  ${DEVCONTAINER_DIR}/update.user.sh
fi
