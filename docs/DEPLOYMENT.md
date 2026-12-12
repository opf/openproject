# NorthTeam production deployment

NorthTeam is a full-stack Rails and Angular application. It cannot be hosted by Cloudflare Pages alone.

## Required runtime

Use the official OpenProject Docker deployment project with a supported, matching stable release. The production environment needs:
- Rails web application and background worker.
- PostgreSQL with durable storage.
- Persistent attachment/file storage.
- Cache service and collaborative-editing service where enabled.
- HTTPS reverse proxy, SMTP, monitoring and backups.

## Deployment process

1. Review the [official Docker Compose installation guide](https://www.openproject.org/docs/installation-and-operations/installation/docker/).
2. Use the [official OpenProject Docker Compose repository](https://github.com/opf/openproject-docker-compose) and its current stable branch/release. Do not deploy the development `dev` branch as production without confirming release compatibility.
3. Generate unique production secrets and keep them out of Git. Do not use example credentials or development defaults.
4. Configure PostgreSQL and attachment volumes with backups and tested restore procedures.
5. Configure the public hostname, TLS termination, SMTP, trusted proxy settings and health monitoring.
6. Deploy a supported image version and run the database migrations using the documented upgrade procedure.
7. Verify the NorthTeam application title, logos, favicon, email templates, authentication, project creation, work packages, permissions, boards, Gantt, calendars, notifications and file uploads.

Cloudflare may provide DNS and proxying to a separately hosted origin. It does not replace the Rails runtime, PostgreSQL or durable file storage.

## Release validation

Do not mark a release as production-ready until:
- The container stack starts cleanly and health checks pass.
- Database migrations complete without errors.
- Data and attachments survive restarts.
- Email delivery and background jobs work.
- A project, work package, board, timeline, calendar and permission workflow have been exercised.
- Backup restoration has been tested.
- The deployed version is pinned and a rollback path is documented.
