# Forgejo

## Running & First-time setup

Start Forgejo through

    docker compose up -d

Visit the URL of your instance (e.g. https://forgejo.local) and make sure to configure an admin account at the bottom.
The remainder of the settings should not be touched in the initial configuration wizard, but (if necessary) be changed
through a `docker-compose.override.yml`.

## Integration with OpenProject

This is not yet officially supported, but on the OpenProject side configure a GitHub repository. On the Forgejo side
you can send Forgejo webhooks and they should work as intended.
