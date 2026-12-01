# OpenProject devcontainers

Hi there! These are the development containers for OpenProject. You can use them from your IDE (RubyMine, VSCode) or
if you don't have one, check out [DevPod](https://devpod.sh).

For VS Code on macOS, you'll need the [Dev Containers](https://marketplace.visualstudio.com/items?itemName=ms-vscode-remote.remote-containers) extension. If starting the dev container fails right away, you may have run into a known permission clash between `docker buildx` and the current Dev Containers extension: it generates files in system temp, which the Docker tooling then promptly fails to process because they are outside the build context. Until that's fixed upstream, temporarily disable file systems entitlements by starting VS Code like so: `BUILDX_BAKE_ENTITLEMENTS_FS=0 code .`

We have the following environments for your convenience:

## Minimal (`/.devcontainer/devcontainer.json`)

This setup pulls up an OpenProject with a PostgreSQL backend. The setup starts the backend and the frontend as separate
processes in a `screen` each, which you can reconnect using `screen -x frontend|backend|worker`.

You can access OpenProject at http://openproject.localhost:3000. You can log in with admin:admin.

All setups also create an `openproject_test` database. The container defaults to `RAILS_ENV=development`, so run
specs with `RAILS_ENV=test bundle exec rspec ...`.

## Hocuspocus (`/.devcontainer/hocuspocus-traefik/devcontainer.json`)

This setup brings up a Traefik reverse proxy alongside the Hocuspocus collaboration server. In contrast to the minimal
setup, OpenProject will now be visible at https://openproject.localhost with a custom CA certificate. Also be sure to
visit https://hocuspocus.localhost in your browser to trust the custom CA certificate temporarily.

## Keycloak (`/.devcontainer/keycloak-traefik/devcontainer.json`)

This setup brings up a Traefik reverse proxy alongside KeyCloak as an authentication source, already configured.
In contrast to the minimal setup, OpenProject will now be visible at https://openproject.localhost with a custom CA
certificate. Also be sure to visit https://keycloak.localhost in your browser to trust the custom CA certificate
temporarily.

Once you configure OpenProject with an enterprise token, the SSO login will start working. You can log in to KeyCloak
with admin:admin.

## SquashTM  (`/.devcontainer/squashtm-traefik/devcontainer.json`)

This setup brings up a Traefik reverse proxy alongside SquashTM for integration testing.
In contrast to the minimal setup, OpenProject will now be visible at https://openproject.localhost with a custom CA
certificate. Also be sure to visit https://squashtm.localhost/squash/ in your browser to trust the custom CA
certificate temporarily.

You can log in to SquashTM with admin:admin.

## Everything (`/.devcontainer/all/devcontainer.json`)

This brings up all features:

- OpenProject ( https://openproject.localhost ; login with admin:admin )
- Hocuspocus ( https://hocuspocus.localhost )
- KeyCloak ( https://keycloak.localhost ; login with admin:admin )
- RustFS as an S3 backend ( https://s3.localhost and https://s3console.localhost ; login with admin:openproject )
- SquashTM ( https://squashtm.localhost/squash/ ; login with admin:admin )

## Manual start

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
