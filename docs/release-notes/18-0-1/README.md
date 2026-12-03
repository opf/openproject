---
title: OpenProject 18.0.1
sidebar_navigation:
    title: 18.0.1
release_version: 18.0.1
release_date: 2026-12-03
---

# OpenProject 18.0.1

Release date: 2026-12-03

We released [OpenProject 18.0.1](https://community.openproject.org/versions/2358).

This release includes an important fix for an issue that caused uploaded attachments to be deleted when using S3 or S3-compatible storage in combination with ClamAV virus scanning. Only Enterprise Corporate customers using this specific configuration are affected by this issue. We strongly recommend that affected customers update to OpenProject 17.9.10 or 18.0.1 as soon as possible.

The release contains a few additional bug fixes and we recommend updating to the newest version.

Below you will find a complete list of all changes and bug fixes.
<!-- BEGIN SECURITY FIXES AUTOMATED SECTION -->
<!-- END SECURITY FIXES AUTOMATED SECTION -->
<!--more-->

<!-- BEGIN RUBY UPDATE AUTOMATED SECTION -->
<!-- END RUBY UPDATE AUTOMATED SECTION -->

## Bug fixes and changes

<!-- Warning: Anything within the below lines will be automatically removed by the release script -->
<!-- BEGIN AUTOMATED SECTION -->

- Bugfix: AI result pane grows past the bottom of the window after dragging \[[#83506](https://community.openproject.org/wp/83506)\]
- Bugfix: RegexpError in GET::API::V3::WorkPackages::WorkPackagesAPI#/:version/work\_packages \[[#83612](https://community.openproject.org/wp/83612)\]
- Bugfix: attachments deleted from S3 when ClamAV is enabled \[[#83674](https://community.openproject.org/wp/83674)\]

<!-- END AUTOMATED SECTION -->
<!-- Warning: Anything above this line will be automatically removed by the release script -->

## Contributions
A big thanks to our Community members for reporting bugs and helping us identify and provide fixes.
This release, special thanks for reporting and finding bugs go to Andreas Eiselt, Matthias Groening.
