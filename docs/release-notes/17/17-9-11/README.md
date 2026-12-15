---
title: OpenProject 17.9.11
sidebar_navigation:
    title: 17.9.11
release_version: 17.9.11
release_date: 2026-12-09
---

# OpenProject 17.9.11

Release date: 2026-12-09

We released [OpenProject 17.9.11](https://community.openproject.org/versions/2361).
The release contains several bug fixes and we recommend updating to the newest version.
Below you will find a complete list of all changes and bug fixes.
<!-- BEGIN SECURITY FIXES AUTOMATED SECTION -->
## Security fixes

### GHSA-2292-2q7f-ghgj - Historical CSV export reveals current private work-package fields after cross-project move
In OpenProject v18.0.1, a member of project A can export a historical work-package view from when a package belonged to A and receive the current subject and description added after that package moved to private project B. The member has no access to B. A fresh direct GET for the package returns 404, and a current-time query/CSV control run under that user excludes it. The historical CSV nevertheless contains B-only text.

This report has been responsibly disclosed by GitHub user [jakebg321](https://github.com/jakebg321) through GitHub advisories.

For more information, please see the [GitHub advisory #GHSA-2292-2q7f-ghgj](https://github.com/opf/openproject/security/advisories/GHSA-2292-2q7f-ghgj)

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
