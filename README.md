# NorthTeam

**Plan together. Deliver with confidence.**

NorthTeam is a collaborative project and work management platform based on the OpenProject community codebase. It brings project administration, work packages, agile boards, Gantt planning, calendars, roadmaps, time tracking, reporting and team collaboration into one self-hosted workspace.

## Platform capabilities

The upstream application provides the operational foundation for:

- Project and portfolio management, project workspaces and administration.
- Work packages, tasks, milestones, bugs, priorities, relations and assignments.
- Agile boards and iterative planning workflows.
- Gantt charts, calendars, timelines, versions and roadmaps.
- Team collaboration through comments, notifications, meetings, wikis, forums, news and document collaboration.
- Roles, memberships, project-level permissions and access controls.
- Time tracking, cost reporting and budgeting capabilities available in the selected edition.
- Queries, overviews and reporting.

NorthTeam-specific branding is layered onto the upstream application while preserving its existing project-management behavior and upstream legal notices.

## Repository

- Product: NorthTeam
- Repository: https://github.com/mbuyiselon39/NORTHTEAM
- Current upstream development branch: `dev`
- Upstream source: https://github.com/opf/openproject
- Deployment guide: [docs/DEPLOYMENT.md](docs/DEPLOYMENT.md)
- Branding and upstream policy: [docs/NORTHTEAM-UPSTREAM.md](docs/NORTHTEAM-UPSTREAM.md)

This is a full Ruby on Rails and Angular application, not a static Vite/React website. Use a supported OpenProject release and its matching deployment configuration.

## Production deployment

NorthTeam requires a persistent application environment with the Rails web application, background worker, PostgreSQL, persistent attachment storage, cache, HTTPS reverse proxy, backups and monitoring. Collaborative editing services should be enabled and configured where required.

Cloudflare Pages alone cannot host this Rails application or provide its persistent database and attachment storage. Cloudflare DNS/proxy may be placed in front of a separately hosted origin. See [docs/DEPLOYMENT.md](docs/DEPLOYMENT.md) and the official [OpenProject Docker Compose deployment guide](https://github.com/opf/openproject-docker-compose).

## Licence and attribution

NorthTeam is a modified distribution based on OpenProject. The upstream code is licensed under the **GNU General Public License version 3 (GPL-3.0)**. Preserve the root `LICENSE`, `COPYRIGHT`, source-file copyright headers, third-party notices and all applicable attributions. NorthTeam modifications must be clearly identified, and distributions must comply with the GPL, including applicable source-availability requirements.

NorthTeam is an independent product identity and is not represented as endorsed by the OpenProject Foundation or OpenProject GmbH.
