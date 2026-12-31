# Docker Development

Setup, services, volumes, and commands are documented in the [devcontainer README](../../.devcontainer/README.md) and the [Docker development setup](../../docs/development/development-environment/docker/README.md). Agent-specific hints:

- `config/database.yml` is generated from the environment by `.devcontainer/update.sh`; do not hand-edit it.
- Run commands inside the container via `bin/compose exec openproject …` (e.g. `bin/compose exec openproject bundle exec rails db:migrate`), not on the host. The legacy name `backend` is translated automatically.
- Run specs in the `backend-test` container with `bin/compose rspec path/to/file_spec.rb`.
- Local port mappings and other overrides live in an untracked override file (root `docker-compose.override.yml` for `bin/compose`, `.devcontainer/docker-compose.override.yml` for the devcontainer tooling); don't assume default ports.
