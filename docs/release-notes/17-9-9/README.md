---
title: OpenProject 17.9.9
sidebar_navigation:
    title: 17.9.9
release_version: 17.9.9
release_date: 2026-12-02
---

# OpenProject 17.9.9

Release date: 2026-12-02

We released [OpenProject 17.9.9](https://community.openproject.org/versions/2357).
The release contains several bug fixes and we recommend updating to the newest version.
Below you will find a complete list of all changes and bug fixes.
<!-- BEGIN SECURITY FIXES AUTOMATED SECTION -->
## Security fixes

### GHSA-3q65-cpc8-6355 - Read-only meeting member can create a hidden backlog section
When creating a meeting section through the API, the permission check skipped sections flagged as a backlog. A user who could only view a meeting, without the "Manage agendas" permission, could create additional backlog sections by sending `backlog: true` to `POST /api/v3/meeting_sections`. These sections are not shown on the agenda and cannot be deleted, so they could only be used to add junk records to a meeting. No meeting content could be read or changed.

The `backlog` flag can no longer be set through the API. Backlog sections are only created internally when a meeting is created. Changing the flag on existing sections is rejected as well.

This report has been responsibly disclosed by Georg Ph. E. Heise of [Lufthansa Industry Solutions GmbH](https://www.lufthansa-industry-solutions.com/).

For more information, please see the [GitHub advisory #GHSA-3q65-cpc8-6355](https://github.com/opf/openproject/security/advisories/GHSA-3q65-cpc8-6355)

### GHSA-4jpw-84wr-35vm - Project attribute help texts disclose private-project-only custom field data and attachment contents to unauthorized users
The attribute help text API (/api/v3/help\_texts), the help text dialog and the custom option endpoint (/api/v3/custom\_options/:id) did not check whether the user may see the custom field behind a help text or option. A logged-in user with no project memberships could read the following data. Anonymous users could read the same data on instances where login is not required, except for attached files.


\- Help texts, captions and field names of project custom fields that are admin-only or are only enabled in projects the user cannot see.
\- Files attached to those help texts.
\- The option labels of admin-only project and work package list custom fields.

Custom field values were never disclosed

This report has been responsibly disclosed by GitHub users [GEONWOOHAN](https://github.com/GEONWOOHAN), [QwQP0](https://github.com/QwQP0), [minnnjuuu](https://github.com/minnnjuuu) and [love09010224](https://github.com/love09010224) through GitHub advisories.

For more information, please see the [GitHub advisory #GHSA-4jpw-84wr-35vm](https://github.com/opf/openproject/security/advisories/GHSA-4jpw-84wr-35vm)

### GHSA-8w3p-gv4j-478w - Six GHSA-hg98 sibling mailer leaks: notification emails render referenced resources with the sender's permissions
Work package references such as `##OP-1234`, and references to projects, users, documents, meetings, forum messages, groups and wiki pages, were resolved with the permissions of whichever user was current at render time instead of the recipient&#x27;s. Affected emails: news created, news comments, forum messages and mentions, new documents, admin announcements, project creation and creation wizard confirmations, and the admin-configured email header and footer.&nbsp;

A recipient could have received the subject, type and status of a work package, or the name of a private project, that they cannot view in the application.

This report has been responsibly disclosed by GitHub user [AlaBYahya](https://github.com/AlaBYahya) through GitHub advisories.

For more information, please see the [GitHub advisory #GHSA-8w3p-gv4j-478w](https://github.com/opf/openproject/security/advisories/GHSA-8w3p-gv4j-478w)

### GHSA-95w7-p5jc-mq6w - With enforced 2FA, a stale session flag lets an attacker who knows a password register an own 2FA device for the victim and log in
Fixed a two-factor authentication (2FA) bypass on OpenProject instances that enforce 2FA. An attacker who knew a user’s password could bypass the user’s existing second factor, sign in, and add an authentication device to the account.

This report has been responsibly disclosed by GitHub user [phr4nky](https://github.com/phr4nky) through GitHub advisories.

For more information, please see the [GitHub advisory #GHSA-95w7-p5jc-mq6w](https://github.com/opf/openproject/security/advisories/GHSA-95w7-p5jc-mq6w)

### GHSA-c863-hjph-wgxg - Non-editable user custom fields remain writable through the API
Administrators can configure user custom fields so that users cannot edit them on their own account, for example for an employee ID. This restriction was only enforced by the account settings page. Through the API (`PATCH /api/v3/users/me`) and the onboarding settings, users could still set values for these fields on their own account.

The restriction is now enforced for all ways of updating a user. Users can only change their own values for custom fields that are marked as editable. Administrators and users with the global permission to create or manage users can still change all fields.

This report has been responsibly disclosed by Georg Ph. E. Heise of [Lufthansa Industry Solutions GmbH](https://www.lufthansa-industry-solutions.com/).

For more information, please see the [GitHub advisory #GHSA-c863-hjph-wgxg](https://github.com/opf/openproject/security/advisories/GHSA-c863-hjph-wgxg)

### GHSA-f2g6-vjcp-29xq - Stored XSS in project custom-field comments
Comments on project attributes were rendered as HTML instead of plain text when shown as a column in the project list. A user allowed to edit project attribute comments could store HTML and CSS that was then rendered for everyone viewing the project list with that column, for example to change the page's appearance. Script execution was prevented by the Content Security Policy, as injected scripts do not carry the required nonce.

Project attribute comments are now always escaped and shown as plain text in the project list.

This report has been responsibly disclosed by Georg Ph. E. Heise of [Lufthansa Industry Solutions GmbH](https://www.lufthansa-industry-solutions.com/).

For more information, please see the [GitHub advisory #GHSA-f2g6-vjcp-29xq](https://github.com/opf/openproject/security/advisories/GHSA-f2g6-vjcp-29xq)

### GHSA-ghh9-9qg3-hpq2 - Known Crass CSS sanitizer bypass remains reachable in OpenProject
OpenProject sanitizes inline `style` attributes in formatted text, such as work package descriptions, using the Crass CSS parser. Crass 1.0.7 mis-tokenized certain malformed `url()` values, so CSS properties that are normally stripped, such as `position: fixed`, could survive sanitization. A user allowed to edit formatted text could use this to place an element over the whole page for other users viewing it, for example to hide or spoof parts of the interface. No script execution was possible.

Crass has been updated to version 1.0.8, which fixes the underlying issue ([GHSA-pq4g-8rxf-4g29](https://github.com/rgrove/crass/security/advisories/GHSA-pq4g-8rxf-4g29) / CVE-2026-116695).

This report has been responsibly disclosed by Georg Ph. E. Heise of [Lufthansa Industry Solutions GmbH](https://www.lufthansa-industry-solutions.com/).

For more information, please see the [GitHub advisory #GHSA-ghh9-9qg3-hpq2](https://github.com/opf/openproject/security/advisories/GHSA-ghh9-9qg3-hpq2)

### GHSA-h2gr-2496-4756 - Internal comments are exported through the BCF export
The BIM edition&#x27;s BCF XML export and the BCF 2.1 comments API returned a work package&#x27;s internal comments without checking the &#x60;view\_internal\_comments&#x60; permission. Any user with &#x60;view\_linked\_issues&#x60; could read the text, author and timestamp of internal comments on BCF issues. The BCF topic&#x27;s &#x60;modified\_author&#x60; could also expose the author of an internal comment. In the BIM edition, the Non member and Anonymous roles have &#x60;view\_linked\_issues&#x60; by default. On public projects, this means logged-in users who are not project members could read internal comments, and so could anonymous visitors if authentication is not required. Only instances with the Internal comments Enterprise add-on enabled are affected.

The BCF endpoints now do not expose internal comments.

This report has been responsibly disclosed by EZO Labs Security (GitHub [superbot-helper](https://github.com/superbot-helper); [https://ezolabs.net](https://ezolabs.net/), [tony@ezolabs.net](mailto:tony@ezolabs.net)) through GitHub advisories.

For more information, please see the [GitHub advisory #GHSA-h2gr-2496-4756](https://github.com/opf/openproject/security/advisories/GHSA-h2gr-2496-4756)

### GHSA-hm9j-pvp8-5jwf - Email change without step-up (web /my/settings and API /api/v3/users/me) enables session-ride → email → password-reset takeover — follow-up to CVE-2026-44733
API endpoints to change user mail addresses were not properly guarded by re-entering the user&#x27;s password

This report has been responsibly disclosed by GitHub user [soloway-alt](https://github.com/soloway-alt) through GitHub advisories.

For more information, please see the [GitHub advisory #GHSA-hm9j-pvp8-5jwf](https://github.com/opf/openproject/security/advisories/GHSA-hm9j-pvp8-5jwf)

### GHSA-hq94-pmr3-h24r - Internal comments leak through the comment filter and the search
The API filter &quot;comment&quot; incorrectly matched internal comments, allowing users to identify whether a hidden comment with a specific content (that had to be known in advance) did exist.

This report has been responsibly disclosed by GitHub user gputier through GitHub advisories.

For more information, please see the [GitHub advisory #GHSA-hq94-pmr3-h24r](https://github.com/opf/openproject/security/advisories/GHSA-hq94-pmr3-h24r)

### GHSA-hxxx-g3gp-2mmx - Repository URL check accepts relative paths: a project admin can run commands on the server through an attacker-written git directory
A user with the &quot;Manage repository&quot; project permission, which grants extensive control over a project&#x27;s repository settings, could get around the check that keeps Git repositories from pointing at directories OpenProject manages. The check only covered absolute paths and file URLs, so relative paths and URLs with unknown schemes skipped it. Such a user could point the repository at a directory whose content they control inside OpenProject&#x27;s checkout directory. When a diff or annotation was viewed in the repository browser, Git applied that directory&#x27;s configuration, which could run arbitrary commands on the server as the OpenProject application user.

For users of the repository module, this functionality is considered a High severity (7.2). Due to the required privileged permissions of Managed Repository, we treat this as a non critical-path vulnerability that does not warrant a pre-announcement.

This report has been responsibly disclosed by GitHub user [phr4nky](https://github.com/phr4nky) through GitHub advisories.

For more information, please see the [GitHub advisory #GHSA-hxxx-g3gp-2mmx](https://github.com/opf/openproject/security/advisories/GHSA-hxxx-g3gp-2mmx)

### GHSA-ppmw-74cv-cr98 - Attachments on other users' work package comments can be deleted and added with `edit_own_work_package_comments` (Reader role)
This report has been responsibly disclosed by GitHub user [phr4nky](https://github.com/phr4nky) through GitHub advisories.

For more information, please see the [GitHub advisory #GHSA-ppmw-74cv-cr98](https://github.com/opf/openproject/security/advisories/GHSA-ppmw-74cv-cr98)

### GHSA-vmfv-x222-v344 - Principal member filter reveals private-project membership of otherwise visible users
The principals API (`/api/v3/principals`) allows filtering by project membership. This filter accepted any project ID without checking whether the requesting user could see that project. By filtering for a private project, a user could find out which of the users they already know through other shared projects are also members of that private project. The members of the private project could not be listed in full, and no roles or project content were disclosed.

The membership filter now only takes projects into account that are visible to the requesting user. Filtering for a project the user cannot see behaves the same as filtering for a project that does not exist.

This report has been responsibly disclosed by Georg Ph. E. Heise of [Lufthansa Industry Solutions GmbH](https://www.lufthansa-industry-solutions.com/).

For more information, please see the [GitHub advisory #GHSA-vmfv-x222-v344](https://github.com/opf/openproject/security/advisories/GHSA-vmfv-x222-v344)

### GHSA-w5j7-48mg-xfph - Anonymous visitors can edit the shared Anonymous profile when public access is enabled
On instances that allow access without logging in, anonymous visitors could change the name of the built-in Anonymous user through the API (`PATCH /api/v3/users/me`), as the update treated it like a user editing their own profile. As this account is shared by all anonymous visitors, the changed name was shown to everyone, for example in activities.

Built-in accounts, such as the Anonymous user, the System user and the deleted user placeholder, can no longer be updated.

This report has been responsibly disclosed by Georg Ph. E. Heise of [Lufthansa Industry Solutions GmbH](https://www.lufthansa-industry-solutions.com/).

For more information, please see the [GitHub advisory #GHSA-w5j7-48mg-xfph](https://github.com/opf/openproject/security/advisories/GHSA-w5j7-48mg-xfph)

<!-- END SECURITY FIXES AUTOMATED SECTION -->
<!--more-->

<!-- BEGIN RUBY UPDATE AUTOMATED SECTION -->
<!-- END RUBY UPDATE AUTOMATED SECTION -->

## Bug fixes and changes

<!-- Warning: Anything within the below lines will be automatically removed by the release script -->
<!-- BEGIN AUTOMATED SECTION -->

No other bug fixes included.

<!-- END AUTOMATED SECTION -->
<!-- Warning: Anything above this line will be automatically removed by the release script -->
