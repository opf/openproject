---
title: OpenProject 18.0.3
sidebar_navigation:
    title: 18.0.3
release_version: 18.0.3
release_date: 2026-12-21
---

# OpenProject 18.0.3

Release date: 2026-12-21

We released [OpenProject 18.0.3](https://community.openproject.org/versions/2362).
The release contains several bug fixes and we recommend updating to the newest version.
Below you will find a complete list of all changes and bug fixes.
<!-- BEGIN SECURITY FIXES AUTOMATED SECTION -->
## Security fixes

### GHSA-57r9-3hm7-9p73 - PATCH /api/v3/documents/:id assigns the raw request body: `journal_ids` moves journals of other projects' work packages onto the caller's document
This report has been responsibly disclosed by GitHub user [phr4nky](https://github.com/phr4nky) through GitHub advisories.

For more information, please see the [GitHub advisory #GHSA-57r9-3hm7-9p73](https://github.com/opf/openproject/security/advisories/GHSA-57r9-3hm7-9p73)

### GHSA-5f94-f2xw-r5v6 - Work package attachment replacement bypasses edit and attachment permissions via narrow update permissions
Users with only narrow work package permissions, such as changing the status, assigning versions, managing subtasks, or moving work packages, could remove or replace the attachments of any work package they can see through the API v3 work package update endpoint, without having the permission to edit work packages or add attachments. Replacing the attachments of an existing work package through this endpoint now requires the &quot;Edit work packages&quot; permission.

This report has been responsibly disclosed by GitHub user [zerochc](https://github.com/zerochc) through GitHub advisories.

For more information, please see the [GitHub advisory #GHSA-5f94-f2xw-r5v6](https://github.com/opf/openproject/security/advisories/GHSA-5f94-f2xw-r5v6)

### GHSA-7jg5-q2gr-95gg - API v3 forms disclose display names of non-visible users/groups, bypassing Principal.visible (OpenProject 18.0.2)
Several API v3 form endpoints (work packages, time entries, memberships and queries) returned the names of users, groups and placeholder users that the requesting user is not allowed to see, when their ID was submitted in the form payload. Additionally, users with the permission to manage members could add such principals to a project through the API. Form payloads now omit principals that are not visible to the requesting user and report them as not existing, query filter values are limited to visible principals, and memberships can no longer be created for principals the requesting user cannot see.

This vulnerability was responsibly disclosed by [N3o-Qwerty](https://github.com/N3o-Qwerty) (White Rabbit Security / W.R.S.).

<br>

For more information, please see the [GitHub advisory #GHSA-7jg5-q2gr-95gg](https://github.com/opf/openproject/security/advisories/GHSA-7jg5-q2gr-95gg)

### GHSA-7wvp-cx57-29xp - RCE via a Git "gitfile" Attachment used as a Local Repository Path
A vulnerability in the Git repository integration could allow a user with permission to manage repositories or create projects to execute arbitrary commands on the OpenProject server. The issue resulted from insufficient validation and isolation of local repository paths and Git configuration.

The fix strengthens repository path validation, prevents Git from invoking repository-configured external programs, and stores remote repositories as bare checkouts without working-tree files. This change will also apply to repositories that have been checked out in the past. Their local working trees will be removed on the next interaction with the repository.

This report has been responsibly disclosed by [Jonas Ampferl](https://github.com/Ampferl) of [Hacking Cult GmbH](https://hackingcult.de/).

For more information, please see the [GitHub advisory #GHSA-7wvp-cx57-29xp](https://github.com/opf/openproject/security/advisories/GHSA-7wvp-cx57-29xp)

### GHSA-925q-w6cc-52hv - Edit sharee without manage_public can publish and unpublish saved queries
Users without the &quot;Manage public project lists&quot; permission could publish or unpublish a project list. This applied to the list&#x27;s owner and to users with edit access to a shared list. The share dialog disabled this option, but the server didn&#x27;t enforce the permission. OpenProject now checks the permission on every publish and unpublish request. Visibility of projects in a published list was never affected: each user still sees only the projects they have access to.

This report has been responsibly disclosed by GitHub user [shura-turtle](https://github.com/shura-turtle) through GitHub advisories.

For more information, please see the [GitHub advisory #GHSA-925q-w6cc-52hv](https://github.com/opf/openproject/security/advisories/GHSA-925q-w6cc-52hv)

### GHSA-g286-c3jm-hf2p - Open redirect after login via back_url
The back\_url parameter on the login page accepted URLs that have a scheme but no host, such as http:/example.org. OpenProject treated these as paths on its own host, but browsers resolve them to a different site. An attacker could send a link to a real OpenProject instance that, after the user logged in, took them to an attacker-controlled page, for example a fake login form that collects credentials. Creating the link needed no account. The same check applies to redirects after single sign-on (OpenID Connect and SAML).

This report has been responsibly disclosed by Jonas Ampferl of [Hacking Cult GmbH](https://hackingcult.de/).

<br>

For more information, please see the [GitHub advisory #GHSA-g286-c3jm-hf2p](https://github.com/opf/openproject/security/advisories/GHSA-g286-c3jm-hf2p)

### GHSA-jj64-9m8j-xrgr - Work-package list PDF export bypasses .visible — leaks current data of historical/baseline work packages
A a member of project A can export a historical work-package view from when a package belonged to A and receive the current subject and description added after that package moved to private project B. The member has no access to B. A fresh direct GET for the package returns 404, and a current-time query/PDF control run under that user excludes it. The historical PDF nevertheless contains B-only text.

This report has been responsibly disclosed individually by GitHub users [Khan Lee](https://github.com/khanwhlee) through GitHub advisories and [Rahil Sahu](https://github.com/RahilSahu) via e-mail.

For more information, please see the [GitHub advisory #GHSA-jj64-9m8j-xrgr](https://github.com/opf/openproject/security/advisories/GHSA-jj64-9m8j-xrgr)

### GHSA-xxxm-ggr8-cxpx - OpenProject 18.0.2 direct CSV export changes another user's private query export settings
Users who could export work packages in a project were able to change the saved export settings of another user&#x27;s private work package query, by requesting the list export directly with that query&#x27;s ID. The export dialog already refused access to these queries, but the direct export endpoint did not check whether the query was visible to the user. Users could also change the export settings of public queries without the permission to manage public queries.

Saved queries passed to work package exports and feeds are now checked for visibility. Export settings can only be saved by users who may also edit the query: the owner with the &quot;Save queries&quot; permission for private queries, and users with the &quot;Manage public queries&quot; permission for public queries. Users without these permissions can still export, but the dialog no longer offers to save the export settings.

This report has been responsibly disclosed by GitHub user [dpfkdlemtp](https://github.com/dpfkdlemtp) through GitHub advisories.

For more information, please see the [GitHub advisory #GHSA-xxxm-ggr8-cxpx](https://github.com/opf/openproject/security/advisories/GHSA-xxxm-ggr8-cxpx)

<!-- END SECURITY FIXES AUTOMATED SECTION -->
<!--more-->

<!-- BEGIN RUBY UPDATE AUTOMATED SECTION -->
<!-- END RUBY UPDATE AUTOMATED SECTION -->

## Bug fixes and changes

<!-- Warning: Anything within the below lines will be automatically removed by the release script -->
<!-- BEGIN AUTOMATED SECTION -->

- Bugfix: AI result pane buttons end below the window while the error banner shows \[[AA-254](https://community.openproject.org/wp/AA-254)\]
- Bugfix: Login page disabled when reducing page width \[[OP-20910](https://community.openproject.org/wp/OP-20910)\]

<!-- END AUTOMATED SECTION -->
<!-- Warning: Anything above this line will be automatically removed by the release script -->

## Contributions
A big thanks to our Community members for reporting bugs and helping us identify and provide fixes.
This release, special thanks for reporting and finding bugs go to Andreas Eiselt.
