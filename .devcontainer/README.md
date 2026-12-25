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
> `devcontainer up --config .devcontainer/all/devcontainer.json`. Container names and host ports are fixed, so only
> one stack runs at a time — see [Multiple worktrees](#multiple-worktrees) when switching checkouts.

### DevPod

[DevPod](https://devpod.sh/) is a standalone GUI and CLI that can create devcontainers. See the
[documentation](https://devpod.sh/docs/developing-in-workspaces/devcontainer-json) for details.

## Lifecycle: what runs when

The container is provisioned by three scripts, wired up as dev container lifecycle hooks:

|Script             |Hook                  |When it runs                                                                           |
|-------------------|----------------------|---------------------------------------------------------------------------------------|
|`update.sh`        |`updateContentCommand`|when the container is created; later only when forced with `devcontainer up --prebuild`|
|`start.sh`         |`postStartCommand`    |whenever the container transitions from stopped to running                             |
|`start.sh --ensure`|`postAttachCommand`   |every time you attach: `devcontainer up` on a running container, or an IDE reconnect   |

`update.sh` provisions the container and keeps it in sync with the current branch: it installs the dependencies (npm
only when `package-lock.json` changed), creates and migrates the database, seeds it only when it came up empty, and
restarts the screens. `start.sh` (re)starts the backend, frontend and worker screens and prints the banner; `--ensure`
only starts screens that are not running, so a crashed puma, frontend or worker comes back on the next `devcontainer up`
or IDE reconnect.

The dev container tooling does not notice a `git checkout` by itself — `updateContentCommand` only reruns when you force
it. So after switching branches:

|Situation                                 |Command                                                                                              |
|------------------------------------------|-----------------------------------------------------------------------------------------------------|
|Fresh setup                               |`devcontainer up`                                                                                    |
|Switch branch (servers up or down)        |`git checkout BRANCH && devcontainer up --prebuild`                                                  |
|A screen died, or just want things running|`devcontainer up`                                                                                    |
|VS Code                                   |"Rebuild Container", or `.devcontainer/update.sh && .devcontainer/start.sh` in the container terminal|
|Something got weird                       |`devcontainer up --remove-existing-container`                                                        |

`--remove-existing-container` is cheap: the gem cache, `tmp/` and PostgreSQL volumes survive it, only the container is
recreated.

### Database recovery

`update.sh` uses `rake db:prepare`, which creates a missing database and migrates it forward. When the database
carries migrations the current branch does not know, e.g. after renumbered or squashed migrations, or when switching
across release branches, preparing fails and `update.sh` recreates the database from scratch (local development
data is lost, the script warns about it). If a migration's body changed but its
version was already applied, no automation can notice; recreate the database
manually with `bin/recreate-database`.

## Multiple worktrees

All checkouts and worktrees of this repository use the same fixed container names (`openproject-dev`,
`openproject-dev-db`, ...) and the same host ports, so only one devcontainer stack can run at a time. They use a good
amount of RAM anyway, so until anyone complains, switching worktrees requires switching containers:

```bash
bin/devcontainer-purge   # removes the OpenProject devcontainer containers of this machine
cd ../other-worktree && devcontainer up
```

`bin/devcontainer-purge` keeps the volumes (database, gems, `tmp/`); images and their layer cache are reused across
worktrees as well, so coming back up should not take too long.

Git commands inside a worktree container need the repository's common git directory, which a worktree only references
through its `.git` file. Create worktrees with `git worktree add --relative-paths` and start them with `devcontainer up
--mount-git-worktree-common-dir` so git works inside the container.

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

### XWiki (`/.devcontainer/xwiki-traefik/devcontainer.json`)

This setup brings up a Traefik reverse proxy alongside [XWiki](https://www.xwiki.org/) and connects both ways with
OpenProject. In contrast to the minimal setup, OpenProject will now be visible at https://openproject.localhost with a
custom CA certificate. Also be sure to visit https://xwiki.localhost in your browser to trust the custom CA certificate
temporarily.

You can log in to XWiki with `superadmin`:`openproject`.

The devcontainer automatically configures most of the integration between OpenProject and XWiki. You still need to
perform the following manual steps:

1. **Wait for the XWiki setup to finish.** On the first start, the `xwiki-setup` container installs the XWiki standard
   flavor and the extensions needed for the integration, which takes several minutes. Follow its progress with
   `docker compose logs -f xwiki-setup`. It is done once it logs `OpenProject connection is set up`.
2. **Activate an enterprise token in OpenProject.** The XWiki integration is an Enterprise add-on. Add a token under
   _Administration > Enterprise edition_. Until then, the XWiki wiki provider is configured but not usable.
3. **Check the XWiki license.** OpenProject Integration (Pro) is a commercial extension that normally comes with a trial
   license. Log in to XWiki as `admin` and open _Administer Wiki > Licenses_. If the OpenProject Integration has no
   valid license, request a trial license there.
4. **Connect your accounts.** Each user links their OpenProject and XWiki accounts once per direction: the first time
   you use XWiki from OpenProject (e.g. linking a wiki page to a work package), and the first time you use OpenProject
   from XWiki (e.g. the OpenProject macro), you are asked to log in on the other side and confirm the OAuth consent
   screen.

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
- XWiki ( https://xwiki.localhost ; login with admin:admin )

> [!WARNING]
> S3 is currently not pre-configured in OpenProject due to [OP-20889](https://community.openproject.org/projects/OP/work_packages/OP-20889/activity).
> See [#27494](https://github.com/opf/openproject/pull/27494) for the automatic configuration of S3.

## Manual start (without the devcontainer CLI)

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

Inside the container, provision it (dependencies, database, seed data). `update.sh` is always safe to re-run, e.g. after
switching branches (see above):

```bash
.devcontainer/update.sh
```

Then start the development server:

```bash
.devcontainer/start.sh
```

Now you need to wait a few minutes for the dev server to be available at http://openproject.localhost:3000

If you need a more complete setup with TLS, add the `traefik` profile to your setup. OpenProject will be available at
https://openproject.localhost with a custom certificate.

To add ClamAV for virus scanning, add the `clamav` profile. To add XWiki, add the `xwiki` and `traefik` profiles.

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
       --profile xwiki \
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

System- and machine-specific compose customizations go into `.devcontainer/docker-compose.override.yml` (git-ignored,
created on the first `devcontainer up`). The dev container tooling merges it into the minimal edition; a plain
`docker compose` run in that directory merges it for any edition. Variables for compose interpolation go into
`.devcontainer/.env` (also git-ignored).

The `update.sh` script updates the container after the start. You can create an `update.user.sh` script that runs
automatically at the end of `update.sh`.

Similarly, you can create a `start.user.sh` script that runs just before the frontend, backend and worker screens are
started. You can set or unset environment variables as needed here.
