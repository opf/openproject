---
title: OpenProject 17.9.10
sidebar_navigation:
    title: 17.9.10
release_version: 17.9.10
release_date: 2026-12-03
---

# OpenProject 17.9.10

Release date: 2026-12-03

We released [OpenProject 17.9.10](https://community.openproject.org/versions/2359).

This release includes an important fix for an issue that caused uploaded attachments to be deleted when using S3 or S3-compatible storage in combination with ClamAV virus scanning. Only Enterprise Corporate customers using this specific configuration are affected by this issue. We strongly recommend that affected customers update to OpenProject 17.9.10 or 18.0.1 as soon as possible.

<!-- BEGIN SECURITY FIXES AUTOMATED SECTION -->
## Security fixes

This release contains 1 security fix (1 high). We strongly recommend that you update immediately.
To give you time to update, we will publish the details 24 hours after this release.
For more information, please see our [statement on security](https://www.openproject.org/docs/security-and-privacy/statement-on-security/).

<!-- END SECURITY FIXES AUTOMATED SECTION -->
<!--more-->

<!-- BEGIN RUBY UPDATE AUTOMATED SECTION -->
<!-- END RUBY UPDATE AUTOMATED SECTION -->

## Bug fixes and changes

<!-- Warning: Anything within the below lines will be automatically removed by the release script -->
<!-- BEGIN AUTOMATED SECTION -->

- Bugfix: attachments deleted from S3 when ClamAV is enabled \[[#83674](https://community.openproject.org/wp/83674)\]

<!-- END AUTOMATED SECTION -->
<!-- Warning: Anything above this line will be automatically removed by the release script -->

## Contributions
A big thanks to our Community members for reporting bugs and helping us identify and provide fixes.
This release, special thanks for reporting and finding bugs go to Matthias Groening.
