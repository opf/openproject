---
sidebar_navigation:
  title: Development setup via docker
  short_title: Setup via Docker
description: OpenProject development setup via docker
keywords: development setup docker
---

# OpenProject development setup via docker

> **Note**: The development environment has been unified into devcontainers — see
> [`.devcontainer/README.md`](../../../../.devcontainer/) for the recommended setup
> (VS Code, RubyMine, the Dev Container CLI, or `bin/compose`). This document covers what remains
> docker-compose-specific: the system test stack, the optional companion services, and the
> standalone TLS proxy. A [migration table](#migration-from-the-legacy-compose-setup) maps the old
> services, commands and environment variables onto the new ones.

The quickest way to get started developing OpenProject is to use the docker setup.

## Requirements

- docker

And nothing else!

## Existing PostgreSQL data

The development database runs PostgreSQL 17 with pgvector (set `POSTGRES_VERSION` in `.env` to change
it) and lives in its own volume, so legacy development data is not picked up automatically. The test
database uses PostgreSQL 18; existing PostgreSQL 17 volumes for it require an explicit upgrade or a
PostgreSQL 17 image and mount override — follow the
[PostgreSQL 18 migration guide](../../../installation-and-operations/misc/migration-to-postgresql18/)
before starting those containers.

## Quick start

To get right into it and just start the application you can just do the following:

```shell
git clone https://github.com/opf/openproject.git
cd openproject

bin/compose setup   # provisions the database and installs the dependencies (run once)
bin/compose start   # starts the stack and the backend, frontend and worker screens
```

Optional: In case you want to develop on the OpenProject _BIM edition_ you need to set the
environmental variable accordingly in your `.env` file.

```shell
OPENPROJECT_EDITION=bim
```

The backend, frontend and worker run as `screen` sessions inside the `openproject` container
(`screen -x backend|frontend|worker` to attach, see the
devcontainer [README](../../../../.devcontainer/)). Once everything is done booting you
can access the application under `http://localhost:3000`.

Optional: In case you want to develop on the OpenProject _BIM edition_ you need
to install all the required dependencies and command line tools to convert IFC
files into XKT files, so that the BIM models can be viewed via the _Xeokit_
BIM viewer. As the conversions are done by background jobs you need install
those tools within the worker screen:

```shell
bin/compose exec openproject sudo -u root setup-bim
```

Please find below instructions on how to start and stop the workers.

Once the containers are done booting you can access the application under `http://localhost:3000`.

### Tests

You can run tests inside the `backend-test` container. You can run specific tests, too.

```shell
# Run all tests (not recommended)
bin/compose rspec

# Run the specified test
bin/compose rspec spec/features/work_package_show_spec.rb
```

***

More details and options follow in the next section.

> **Note**: docker compose needs access to at least 4GB of RAM. E.g. for Mac, this requires
> to [increase the default limit of the virtualized host](https://docs.docker.com/docker-for-mac/).
> Signs of lacking memory include an "Exit status 137" in the frontend container.

## Step-by-step Setup

### 1) Checkout the code

First you will need to check out the code as usual.

```shell
git clone https://github.com/opf/openproject.git
```

This will check out the dev branch in `openproject`. **Change into that directory.**

If you have OpenProject checked out already make sure that you do not have a `config/database.yml`
as that will interfere with the database connection inside the docker containers.

### 2) Configure environment

Copy the env example to `.env`

```shell
cp .env.example .env
```

Afterward, set the environment variables to your liking. (`DEV_UID` and `DEV_GID` are no longer needed —
the devcontainer adjusts the user IDs automatically.)

`docker compose` will load the env from this file.

The stack publishes the backend on `PORT` (default `3000`) and the frontend on `FE_PORT` (default `4200`).
If one of these ports is already in use, change `PORT` or `FE_PORT` in your `.env` file.

You will also want to create a `docker-compose.override.yml` file for local changes, e.g. exposing further ports such
as the database or VNC. To replace a setting from `docker-compose.yml` rather than extending it, see the instructions
for [!reset](https://docs.docker.com/reference/compose-file/merge/#reset-value) and
[!override](https://docs.docker.com/reference/compose-file/merge/#replace-value). Note that when using the devcontainer
tooling (VS Code, Dev Container CLI) instead of `bin/compose`, the override file is
`.devcontainer/docker-compose.override.yml`.

There is an example you can use out of the box.

```shell
cp docker-compose.override.example.yml docker-compose.override.yml
```

### 3) Create the shared `gateway` network (optional)

The development and test stacks do not need it. The optional companion services (GitLab, Garage,
Nextcloud, Forgejo, Jira Software) and the TLS proxy described under [TLS support](#tls-support)
join a shared docker network called `gateway` — create it once if you run any of them:

```shell
docker network create gateway 2>/dev/null || true
```

### 4) Setup database and install dependencies

```shell
bin/compose setup
```

This starts the stack and runs `.devcontainer/update.sh` inside the `openproject` container, which
installs the dependencies, creates and seeds the database, and prepares the test database. The script
is idempotent and also brings the database back into sync after switching branches.

### 5) Start the stack

```shell
bin/compose start
```

This starts the `openproject` container (with the database and the certificate bundle as dependencies)
and launches the backend, frontend and worker as `screen` sessions inside it. Attach to them with
`screen -x backend|frontend|worker` (detach with `Ctrl+A+D`); their logs are also written to
`.devcontainer/logs/`.

The test containers are defined in `.devcontainer/testing/` behind the `testing` profile — see
[Running tests](#running-tests).

The first run can take quite a long time while all gems are installed. They are cached in a docker
volume, so subsequent runs start a lot quicker.

Wait until you see `✔ Compiled successfully.` in the frontend screen and the success message from Puma
in the backend screen. You can now access OpenProject under `http://localhost:3000`. The frontend on
port `4200` only serves the frontend assets, which it rebuilds when you change frontend code; it does
not serve the application itself.

Again the first request to the server can take some time too. But subsequent requests will be a lot faster.

Changes you make to the code will be picked up automatically. No need to restart anything.

### Volumes

The development stack has volumes for

- the database (`_postgresql-data`)
- the bundle (rubygems) (`_bundle`)
- the tmp directory (`_openproject-tmp`) — including `tmp/local_secret.txt` (the development secret
  key, keep it or everyone gets logged out and encrypted data becomes unreadable) and `tmp/files/`
  (uploaded attachments)

The test stack has volumes for

- the test database (`_pgdata-test`) and the test tmp directory (`_tmp-test`)
- the test frontend assets (`_fedata-test`) and the browser downloads (`_downloads-test`)
- the shared attachments (`_opdata`) and bundle (`_bundle`)

This means these will stay between runs even if you stop (or remove) and restart the containers. If you want to reset
the data you can delete the docker volumes via `docker volume rm`, or `bin/compose reset` for everything of this
checkout.

## Running tests

`bin/compose rspec` starts the test stack (`.devcontainer/testing/`, profile `testing`), waits until
it is ready, and runs the specs inside the `backend-test` container. To start the stack manually:

```shell
docker compose --profile testing up -d backend-test
```

Afterward, you can start the tests in the running `backend-test` container:

```shell
docker compose exec backend-test bundle exec rspec
```

or for running a particular test

```shell
docker compose exec backend-test bundle exec rspec path/to/some_spec.rb
```

Tests are run within Selenium containers, on a small local Selenium grid. You can connect to the containers via VNC if
you want to see what the browsers are doing. `gvncviewer` or `vinagre` on Linux is a good tool for this. Set any port in
the `docker-compose.override.yml` to access a container of a specific browser. The override example contains a
commented-out mapping that exposes the `chrome` container on port 5900. The password is `secret` for all.

Adding additional external docker networks to the test services like `backend-test` (e.g. inside the
`docker-compose.override.yml`) breaks the functionality of the Selenium service. This results in failing tests running
inside a Selenium context, like feature and UI tests.

```text
Selenium::WebDriver::Error::UnknownError:
  unknown error: net::ERR_CONNECTION_REFUSED
    (Session info: chrome=130.0.6723.91)
```

If this happens just comment out the network overrides.

## TLS support

Within `docker/dev/tls` compose files are provided, that elevate the development stack to be run under full TLS
encryption. This simulates much more accurately production environments, and it allows you to connect other services
into your development stack. This needs a couple of steps of more setup complexity, so you should only proceed, if you
really need or want it.

As an overview, you need to take the following, additional steps:

1. Set up a local certificate authority and reverse proxy
2. Extract created root certificate and install it into system and browsers
3. Amend docker containers with labels for reverse proxy

At the end you will be running two separate docker-compose stacks:

1. the normal stack in the root of the repository, and
2. the stack defined in `docker/dev/tls` that runs the CA and reverse proxy.

If the setup is successful, you will be able to access the local OpenProject application
under `https://openproject.local`. Of course, the host name is replaceable.

### Resolving host names

The current setup uses a simplified way to resolve host names. In order to do so, we redirect all host names, that
should be resolved by the proxy, to localhost. The `traefik` proxy is configured to listen to the localhost ports `80`
and `443` and redirect those requests to the specific container. To make it happen, you need to add every hostname you
define for your services to your `/etc/hosts`.

```shell
127.0.0.1   openproject.local openproject-assets.local traefik.local hocuspocus.local
::1         openproject.local openproject-assets.local traefik.local hocuspocus.local
```

Each optional service under `docker/dev` that you run behind the proxy needs its own entry:

| Service       | Host name             |
|---------------|-----------------------|
| Garage        | `garage.local`        |
| GitLab        | `gitlab.local`        |
| Jira Software | `jira-software.local` |
| Keycloak      | `keycloak.local`      |
| Nextcloud     | `nextcloud.local`     |
| SquashTM      | `squashtm.local`      |
| XWiki         | `xwiki.local`         |

When adding a new service, the host name is the one used in its traefik `Host(...)` rule.

### Local certificate authority

We use [traefik](https://traefik.io/) as a reverse proxy and [step-ca](https://smallstep.com/docs/step-ca/) as a local
certificate authority, so that you can enhance your development setup with TLS encryption without being forced to have
an active internet connection. A compose file exists that runs those two services.

```shell
# Create a file that serves as a certificate store
touch docker/dev/tls/acme.json
chmod 0600 docker/dev/tls/acme.json

# Start certificate authority and reverse proxy
docker compose --project-directory docker/dev/tls up -d

# OPTIONAL: Change certificate duration to 1y - the values can be changed to any desired value
# restart stack afterwards
docker compose --project-directory docker/dev/tls exec step step ca provisioner \
  update acme --x509-min-dur=24h --x509-max-dur=8760h --x509-default-dur=8760h
docker compose --project-directory docker/dev/tls stop
docker compose --project-directory docker/dev/tls up -d
```

`step` will create the root CA, which is later stored in a persisted volume. You need to install this root CA on your
machine and your browsers, so that any issued certificate is considered trusted. This process however is very dependent
on your OS.

When requesting TLS certificates `step` will make TLS challenges. For this reason we need to amend the `traefik` service
and add aliases with the domain names of each service, that needs TLS-encrypted access. We prepared an example file
at `docker/dev/tls/docker-compose.override.example.yml`.

```shell
# Copy the override example
cp docker/dev/tls/docker-compose.override.example.yml docker/dev/tls/docker-compose.override.yml
```

### Install root CA

In this section you can find the ways, of how to make the just generated root CA available to your machine, the docker
container and your browser.

#### Browser

You need to import the created root certificate into the browser you use. Be aware, that the certificate you want to
import cannot be located in a directory only accessible by root users, as the browser won't be able to import from
there. Instead, you can copy the certificate from the docker container to any temporary location.

```shell
# Copy root certificate to any temporary location
docker compose --project-directory docker/dev/tls cp step:/home/step/certs/root_ca.crt $HOME/tmp/root_ca.crt
```

The installation of the certificate into the browser depends on the browser you are using, so you should check the docs
for that specific browser.

#### Debian/Ubuntu

On Debian, you need to add the generated root CA to system certificates bundle.

```shell
# Copy the .crt file into CA certificate location.
# You need `sudo` permission to execute this.
docker compose --project-directory docker/dev/tls cp \
 step:/home/step/certs/root_ca.crt /usr/local/share/ca-certificates/OpenProject_Development_Root_CA.crt

# Create symbolic link
ln -s /usr/local/share/ca-certificates/OpenProject_Development_Root_CA.crt /etc/ssl/certs/OpenProject_Development_Root_CA.pem

# Update certificate bundle
update-ca-certificates
```

After that the generated root CA should be inside `/etc/ssl/certs/ca-certificates.crt`.

#### Fedora

On Fedora, you need to add the root CA to the trusted system authorities.

```shell
# Copy root certificate to any temporary location
docker compose --project-directory docker/dev/tls cp step:/home/step/certs/root_ca.crt $HOME/tmp/root_ca.crt
sudo cp $HOME/tmp/root_ca.crt /etc/pki/ca-trust/source/anchors/OpenProject_Development_Root_CA.crt
sudo update-ca-trust
```

#### Arch

On ArchLinux, you need to install the root CA into the trusted system authorities.

```shell
# Copy root certificate to any temporary location
docker compose --project-directory docker/dev/tls cp step:/home/step/certs/root_ca.crt $HOME/tmp/root_ca.crt
sudo install -Dm644 $HOME/tmp/root_ca.crt /etc/ca-certificates/trust-source/anchors/OpenProject_Development_Root_CA.crt
sudo update-ca-trust
```

#### NixOS

On NixOS, you need to add the generated root CA to system certificates bundle. To do so, you need to persist the
certificate on your system.

```shell
# Copy the .crt file into a persisted location in your file system.
docker compose --project-directory docker/dev/tls cp step:/home/step/certs/root_ca.crt path_to_root_ca.crt
```

Add the following option to your NixOS configuration:

```text
security.pki.certificateFiles = [ path_to_root_ca.crt ];
```

Then rebuild your system. After that the generated root CA should be inside `/etc/ssl/certs/ca-certificates.crt`.

### Reverse proxy

After installing the root CA on your system, you need to start the reverse proxy, which now should be able to verify the
issued certificated requested from `step-ca`.

```shell
# Restart full proxy and ca stack
docker compose --project-directory docker/dev/tls down
docker compose --project-directory docker/dev/tls up -d
```

It will take a couple of seconds to start, as there is a health check in the step container.

### Amend Docker services for local TLS

The `docker/dev/tls` proxy stack routes HTTPS for services on the shared `gateway` network. For a
companion service, add its traefik labels and the `external` network via your
`docker-compose.override.yml` — an example configuration is provided in
`docker/dev/tls/docker-compose.core-override.example.yml`; adjust hostnames as necessary.

For OpenProject itself, prefer the integrated TLS editions instead: the `*-traefik` devcontainer
configurations (`.devcontainer/keycloak-traefik`, `.devcontainer/hocuspocus-traefik`,
`.devcontainer/xwiki-traefik`, `.devcontainer/all`) bring up the proxy and the CA for the development
stack — see the [devcontainer README](../../../../.devcontainer/).

### Adding a new service

Some development tasks require you to run separate services that interact with OpenProject. For example, you might want
to have Nextcloud running to test the Nextcloud-OpenProject integration. To do this, you'll need to follow some steps:

1. Add the Nextcloud service to your `docker-compose.override.yml`, with the appropriate traefik labels, network, and
   ca-bundle mounted.
2. Make sure step-ca can reach it to validate it for SSH. In `docker/dev/tls/docker-compose.override.yml`, add the host
   to the `aliases` section of the traefik networking.
3. Add the host name to your `/etc/hosts` (see [Resolving host names](#resolving-host-names)).

### Alternative: Using Let's encrypt

An alternative approach is to issue certificates through Let's encrypt. This allows you to skip steps related to usage
and setup of a custom, non-trusted CA. However, it requires that you have access to a domain name that you control and
requires an additional step to make the reverse proxy publicly reachable, which is not in the scope of what this
documentation can cover.

If you need such a setup, you can change the `docker-compose.override.yml` for the reverse proxy, to use `letsencrypt`
(see the corresponding `docker-compose.override.example.yml`). Make sure to export an environment variable, or define
it in the `.env` files, with your alternative DNS zone before starting anything via docker compose. For example:

```shell
export OPENPROJECT_DOCKER_DEV_TLD=dev.example.com
docker compose up -d backend frontend
```

Will make your containers available under openproject.dev.example.com and openproject-assets.dev.example.com respectively.

### Troubleshooting

After this setup you should be able to access your OpenProject development instance at `https://openproject.local`. If
something went wrong, check if your problem is listed here.

#### Certificate invalid

At times, the issued certificate has a wrong start date. This is a known problem, that happens when the system clock is
synchronized after the certificate was issued from `traefik`. This usually can occur, if the docker process was
suspended and continued at a later time. To fix it, restart your proxy stack.

```shell
docker compose --project-directory docker/dev/tls down
docker compose --project-directory docker/dev/tls up -d
```

#### Blank page on `openproject.local`

A blank page on `openproject.local`  can indicate that compilation is either in progress or has failed. To investigate, check the frontend container output:

```shell
docker compose logs frontend`
```

Sometimes compilation errors can occur due to broken node_modules state(for example after switching branches or partial installations). It can be resolved by removing node_modules and installing from scratch:

```shell
rm -rf frontend/node_modules/
docker compose run --rm frontend npm install
```

Then restart both the frontend service:

```shell
docker compose restart frontend
```

If the issue persists, clear your browser cache and reload the page.
Cached assets from a previous build may prevent the updated frontend from loading correctly.

## GitLab CE Service

Within `.devcontainer/services/gitlab` (the old `docker/dev/gitlab` path keeps working) a compose file
is provided for running local Gitlab instance with TLS support. This provides
a production like environment for testing the OpenProject GitLab integration against a community edition GitLab instance
accessible on `https://gitlab.local`.

> NOTE: Configure [TLS Support](#tls-support) first before starting the GitLab service

See [Install GitLab using Docker Compose](https://docs.gitlab.com/ee/install/docker.html#install-gitlab-using-docker-compose)
official GitLab documentation.

### Running the GitLab Instance

Start up the docker compose service for gitlab as follows:

```shell
docker compose --project-directory docker/dev/gitlab up -d
```

### Initial password

Once the GitLab service is started and running, you can access the initial `root` user password as follows:

```shell
docker compose --project-directory docker/dev/gitlab exec -it gitlab grep 'Password:' /etc/gitlab/initial_root_password
```

Should you need to reset your root password, execute the following command:

```shell
docker compose --project-directory docker/dev/gitlab exec -it gitlab gitlab-rake "gitlab:password:reset[root]"
```

## Keycloak Service

> NOTE: OpenID connect is an enterprise feature in OpenProject. So, to be able to use this feature for development setup, we need to have an Enterprise edition token which is restricted to the domain `openproject.localhost`

Keycloak is provided as a devcontainer edition: start it with
`devcontainer up --config .devcontainer/keycloak-traefik/devcontainer.json` (or use
`.devcontainer/all`) — see the [devcontainer README](../../../../.devcontainer/). It brings
up Keycloak and the TLS proxy already configured. The standalone `docker/dev/keycloak` compose file
from before the unification has been removed; its custom theme lives on in
`.devcontainer/services/keycloak/themes`.

Once Keycloak is up, you can log in with `admin`/`admin`. To connect OpenProject to it, see
[Setup OIDC (keycloak) integration for OpenProject](../../../system-admin-guide/authentication/openid-providers/).
Upon setting up everything correctly, a login with `keycloak` option appears on the OpenProject login page.

## Garage Service (local S3 storage backend)

Within `.devcontainer/services/garage` (the old `docker/dev/garage` path keeps working) a compose file is provided for
running a local [Garage](https://garagehq.deuxfleurs.fr/) instance, an S3 compatible data store which can be used for
simulating uploads of files to S3.
Without TLS, its S3 API is available on `http://localhost:3900`. When running with TLS support, it is accessible on `https://garage.local`, which requires adding `garage.local` to your `/etc/hosts` (see [Resolving host names](#resolving-host-names)).

### Running the Garage Instance

Garage needs a one-time bootstrap (cluster layout, bucket, access key and CORS rules) after it has started. The setup script takes care of both:

```shell
docker/dev/garage/setup
```

This starts Garage in the foreground so you can follow its logs, and creates a bucket named `openproject-uploads` which is used to store uploaded files. Stop it with `Ctrl+C`. Pass `--detach` to run it in the background instead. The bootstrap is idempotent, so the script can be used to start Garage every time.

To point OpenProject at Garage, copy the environment variables from
`docker/dev/garage/docker-compose.core-override.example.yml` (or the TLS variant under
`docker/dev/tls/`) into your `docker-compose.override.yml` for the `openproject` service, or configure
the S3 storage in OpenProject's administration UI. Afterwards restart the stack to apply the changes:

```shell
bin/compose restart
```

As `.env` is loaded in the test environment as well, add `OPENPROJECT_ATTACHMENTS__STORAGE=file` to a
`.env.test` file to keep running the test suite against local file storage.

Garage does not come with a management UI. To inspect the uploaded files, use the AWS CLI provided by the compose file:

```shell
docker compose --project-directory docker/dev/garage run --rm aws s3 ls --recursive s3://openproject-uploads/
```

## Local files

Running the docker images will change some of your local files in the mounted code directory. The
file `frontend/package-lock.json` may be modified. You can just reset these changes if you want to commit something or
pull the latest changes.

## Debugging

It's common to just start a debugger within ruby code using `binding.pry`. This works as expected with the application
running as shown above.

However, keep in mind that you won't see the pry console unless you attach to the container or use
`bin/compose run` (backend in the foreground). The development container has the fixed name
`openproject-dev`:

```shell
# Check all running services and their containers.
docker compose ps

# Attach to the container
docker attach openproject-dev
```

Inside the `backend` container you have a standard rails console. If you attached to the container **after** you run
into your breakpoint, you won't see the common lines pry will print before your prompt.

To detach from the `backend` container without stopping it, you can use `CTRL+P, CTRL+Q`. Using `CTRL+C` works, too, but
it will close and restart the backend container.

## Updates

When a dependency of the image or the base image itself is changed you may need rebuild the image. For instance when the
Ruby version is updated you may run into an error like the following when
running `bin/compose setup`:

```text
Your Ruby version is 2.7.6, but your Gemfile specified ~> 3.2.3
```

This means that the current image is out-dated. You can update it like this:

```shell
bin/compose build --pull openproject
```

## Migrating Your Local Database Between Docker Versions

When upgrading your local development stack (e.g., after pulling the latest dev branch or updating Docker images),
you may want to preserve your PostgreSQL data. This guide outlines the correct steps to safely migrate your data.

### Context

The database volume may be recreated or become incompatible if you:

- rebuild Docker images,
- upgrade PostgreSQL,
- change volume mounts.

To avoid data loss, dump your database before tearing anything down.

### Step-by-step

1. Start your current environment with the existing database and backend images.
Make sure the database service is running normally.
2. Create a database dump using a PostgreSQL-compatible tool such as `pg_dump` or `pg_dumpall`.
This ensures you have a consistent export of your data before making any destructive changes.
3. Copy the resulting dump file from inside the database container to your local machine,
so it remains accessible after removing the Docker volumes. The development database runs in the
container `openproject-dev-db` (service `postgresql`).

```shell
# Copying backup to the local machine:
docker compose exec -T <db-container-name> pg_dump -U <db-user> <db-name> > openproject_backup.sql

#or

docker compose exec -T <db-container-name> pg_dumpall -U <db-user> > openproject_full_backup.sql
```

4. Shut down the Docker stack. If you want a clean reset, make sure to remove the database volume.
5. Update the codebase by pulling the latest changes from the dev branch.
You may also want to update Docker base images at this stage.
6. Rebuild the backend image to ensure it’s aligned with the current code and dependency versions.
7. Start only the database service, allowing it to initialize with a clean or migrated volume, depending on your setup.
8. Copy your previously saved database dump back into the container and restore it into the PostgreSQL instance
or load the dump from local machine. This will rehydrate the new database with your old data.

```shell
# Copying backup from the local machine:
docker compose cp openproject_backup.sql <db-container-name>:/tmp/openproject_backup.sql

# Load dump to the DB
docker compose exec -T <db-container-name> psql -U <db-user> <db-name> -f /tmp/openproject_backup.sql
```

9. Start the remaining services using the standard setup process (`bin/compose start`). The stack should now function as expected, with your previous data restored and the environment updated.

## Migration from the legacy compose setup

| Before | Now |
|---|---|
| `backend`, `frontend`, `worker` services | one `openproject` container; the three run as `screen` sessions inside it (`bin/compose start`) |
| `db` service | `postgresql` service (container `openproject-dev-db`) |
| `cache` (memcached) service | dropped — development caching is off by default; re-add it via an override file if you need it |
| `hocuspocus` service | provided by the devcontainer editions (`.devcontainer/services/hocuspocus`) |
| standalone `docker/dev/keycloak`, `docker/dev/squashtm`, `docker/dev/xwiki` compose files | devcontainer editions (`.devcontainer/*-traefik`, `.devcontainer/all`) and `.devcontainer/services/*`; the keycloak theme moved into `.devcontainer/services/keycloak/themes` |
| `DEV_UID` / `DEV_GID` in `.env` | not needed — the devcontainer adjusts user IDs automatically |
| `LOCAL_DEV_CHECK` | gone with the legacy compose gate |
| `OPENPROJECT_DEV_HOST` / `OPENPROJECT_DEV_URL` | superseded by `OPENPROJECT_DOCKER_DEV_TLD` (default `localhost`) |
| hardcoded SSRF allowlist in the legacy compose | the devcontainer computes it from the running services; adjust via `start.user.sh` |
| `docker compose exec backend …` | `bin/compose exec openproject …` (the legacy names are translated automatically) |
| root `docker-compose.override.yml` | unchanged for `bin/compose` and plain `docker compose`; use `.devcontainer/docker-compose.override.yml` for the devcontainer tooling |
| `PORT`, `FE_PORT`, `DB_USERNAME`, `DB_PASSWORD`, `DB_DATABASE`, `DB_HOST`, `DB_PORT`, `OPENPROJECT_EDITION`, `OPENPROJECT_RAILS__RELATIVE__URL__ROOT`, hocuspocus URL/secret, `POSTGRES_VERSION`, `CI_JOBS`, `CKEDITOR_BUILD_DIR` | unchanged — still read from `.env` |
