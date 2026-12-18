# OpenProject devcontainers

Hi there! These are the development containers for OpenProject. You can use them from your IDE (RubyMine, VSCode) or
if you don't have one, check out the [Dev Container CLI](https://github.com/devcontainers/cli) or [DevPod](https://devpod.sh).

## Tools

> [!NOTE]
> All of these tools need the [Docker Engine](https://docs.docker.com/engine/) and likely won't work with Podman. The
> Docker Engine is fully open source (as opposed to Docker Desktop, which is a commercial software).

### RubyMine (or other JetBrains alternatives)

Go do `Tools` &rarr; `Services` &rarr; `Dev containers` to manage dev containers. Alternatively, you can open the
`devcontainer.json` files of the edition you want to start and click on the blue cube next to the first line of the
file to create a development container.

See the [JetBrains documentation](https://www.jetbrains.com/help/ruby/connect-to-devcontainer.html) for details.

### VS Code

For VS Code, you will need the
[Dev Containers](https://marketplace.visualstudio.com/items?itemName=ms-vscode-remote.remote-containers) extension.

See the [Microsoft documentation](https://code.visualstudio.com/docs/devcontainers/containers) for details.

All dev containers install the recommended extensions for Ruby (Ruby LSP), ERB (Herb LSP), TypeScript (ESLint),
Angular templates and EditorConfig.

> [!TIP]
> If starting the dev container fails right away, you may have run into a known permission clash between `docker buildx`
> and the current Dev Containers extension. It generates files in system temp, which the Docker tooling then promptly
> fails to process because they are outside the build context. Until this bug is fixed upstream, temporarily disable
> file systems entitlements by starting VS Code with the following options: `BUILDX_BAKE_ENTITLEMENTS_FS=0 code .`

### Dev Container CLI

The [Dev Container CLI](https://github.com/devcontainers/cli) lets you run development containers without an IDE.
The tooling relies on installing NodeJS on your host machine.

```bash
devcontainer up    # build, provision, then start backend/frontend/worker (first run takes a while)
devcontainer up --prebuild                      # force reapplying update.sh and update.user.sh
devcontainer up --remove-existing-container     # force a full rebuild of the container (not the volumes though)
```

To run command in the container, use `devcontainer exec`, for example:

```bash
devcontainer exec --remote-env RAILS_ENV=test bundle exec rspec spec/models/work_package_spec.rb
```

> [!TIP]
> `devcontainer exec` does not pass host environment variables into the container, so set things like `RAILS_ENV` inside
> the command. To use an edition other than the minimal one, pass `--config` to both commands, for example
> `devcontainer up --config .devcontainer/all/devcontainer.json`. Host ports 3000 and 4200 are fixed, so run
> `docker compose down` in the `.devcontainer` directory of any other checkout before starting this one.

### DevPod

[DevPod](https://devpod.sh/) is a standalone GUI and CLI that can create devcontainers. See the
[documentation](https://devpod.sh/docs/developing-in-workspaces/devcontainer-json) for details.

## Editions

### Minimal (`/.devcontainer/devcontainer.json`)

This setup pulls up an OpenProject with a PostgreSQL backend. The setup starts the backend and the frontend as separate
processes in a `screen` each, which you can reconnect using `screen -x frontend|backend|worker`.

You can access OpenProject at http://openproject.localhost:3000. You can log in with admin:admin.

All setups also create an `openproject_test` database. The container defaults to `RAILS_ENV=development`, so run
specs with `RAILS_ENV=test bundle exec rspec ...`.

### Hocuspocus (`/.devcontainer/hocuspocus-traefik/devcontainer.json`)

This setup brings up a Traefik reverse proxy alongside the Hocuspocus collaboration server. In contrast to the minimal
setup, OpenProject will now be visible at https://openproject.localhost with a custom CA certificate. Also be sure to
visit https://hocuspocus.localhost in your browser to trust the custom CA certificate temporarily.

### Keycloak (`/.devcontainer/keycloak-traefik/devcontainer.json`)

This setup brings up a Traefik reverse proxy alongside KeyCloak as an authentication source, already configured.
In contrast to the minimal setup, OpenProject will now be visible at https://openproject.localhost with a custom CA
certificate. Also be sure to visit https://keycloak.localhost in your browser to trust the custom CA certificate
temporarily.

Once you configure OpenProject with an enterprise token, the SSO login will start working. You can log in to KeyCloak
with admin:admin.

### SquashTM  (`/.devcontainer/squashtm-traefik/devcontainer.json`)

This setup brings up a Traefik reverse proxy alongside SquashTM for integration testing.
In contrast to the minimal setup, OpenProject will now be visible at https://openproject.localhost with a custom CA
certificate. Also be sure to visit https://squashtm.localhost/squash/ in your browser to trust the custom CA
certificate temporarily.

You can log in to SquashTM with admin:admin.

### ClamAV (`/.devcontainer/clamav/devcontainer.json`)

This setup brings up a [ClamAV](https://www.clamav.net/) daemon for testing the virus scanning of attachments. When
`start.sh` can resolve the `clamav` container, it configures OpenProject to use the `ClamAV (Host)` mode with
`clamav:3310` as the target. The connection goes directly to the container, not through Traefik. Because these settings come from environment variables, they cannot be changed
under _Administration > Files > Attachments > Virus scanning_.

Virus scanning is an Enterprise add-on, so you need to configure OpenProject with an enterprise token before uploaded
files are scanned.

> [!NOTE]
> ClamAV needs about 2-3 GB of RAM. On the first start, it downloads the virus signatures, which are kept in the
> `clamav-db` volume. It can take a few minutes until the daemon accepts connections. Until then, scans fail and are
> retried. You can check the status with `docker compose ps clamav`.

To test the detection, upload the [EICAR test file](https://www.eicar.org/download-anti-malware-testfile/). It is
harmless, but your local virus scanner may quarantine it.

### Everything (`/.devcontainer/all/devcontainer.json`)

This brings up all features:

- OpenProject ( https://openproject.localhost ; login with admin:admin )
- Hocuspocus ( https://hocuspocus.localhost )
- Keycloak ( https://keycloak.localhost ; login with admin:admin )
- RustFS as an S3 backend ( https://s3.localhost and https://s3console.localhost ; login with admin:openproject )
- SquashTM ( https://squashtm.localhost/squash/ ; login with admin:admin )
- ClamAV ( `clamav:3310` from within the OpenProject container )

> [!WARNING]
> S3 is currently not pre-configured in OpenProject due to [OP-20889](https://community.openproject.org/projects/OP/work_packages/OP-20889/activity).
> See [#27494](https://github.com/opf/openproject/pull/27494) for the automatic configuration of S3.

## Manual start

> [!WARNING]
> This mechanism is intended as a fallback if you don't want to install additional tools. For an easier setup, use one
> of the tools mentioned above.

You can also use the docker-compose files to start the development container manually. To start a basic development
environment, run the following command:

```
docker compose --profile base up -d
```

You can then open a shell inside the container:

```
docker compose exec openproject /bin/bash 
```

Inside the container you can now update the dependencies:

```bash
.devcontainer/update.sh
```

Finally, you can start the development server:

```bash
.devcontainer/start.sh
```

Now you need to wait a few minutes for the dev server to be available at http://openproject.localhost:3000

If you need a more complete setup with TLS, add the `traefik` profile to your setup. OpenProject will be available at
https://openproject.localhost with a custom certificate.

To add ClamAV for virus scanning, add the `clamav` profile.

Should you need to completely reset your dev environment, use the following command:

```bash
docker compose \
       --profile base \
       --profile traefik \
       --profile keycloak \
       --profile s3 \
       --profile hocuspocus \
       --profile squashtm \
       --profile clamav \
       down --volumes --remove-orphans
```

## Debugging

The frontend, backend and worker are running inside screens. You can access each of the screens with the following
commands:

```
screen -x frontend
screen -x backend
screen -x worker
```

You can also find the full logs in `.devcontainer/logs` after they have started.

## Customizing the start and update script

The `update.sh` script updates the container after the start. You can create an `update.user.sh` script that runs
automatically at the end of `update.sh`.

Similarly, you can create a `start.user.sh` script that runs just before the frontend, backend and worker screens are
started. You can set or unset environment variables as needed here.
