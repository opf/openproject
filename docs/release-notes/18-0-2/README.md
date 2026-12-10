---
title: OpenProject 18.0.2
sidebar_navigation:
    title: 18.0.2
release_version: 18.0.2
release_date: 2026-12-09
---

# OpenProject 18.0.2

Release date: 2026-12-09

We released [OpenProject 18.0.2](https://community.openproject.org/versions/2360).
The release contains several bug fixes and we recommend updating to the newest version.
Below you will find a complete list of all changes and bug fixes.
<!-- BEGIN SECURITY FIXES AUTOMATED SECTION -->
## Security fixes

This release contains 4 security fixes (1 high, 2 medium, 1 low). We strongly recommend that you update immediately.
To give you time to update, we will publish the details 24 hours after this release.
For more information, please see our [statement on security](https://www.openproject.org/docs/security-and-privacy/statement-on-security/).

<!-- END SECURITY FIXES AUTOMATED SECTION -->
<!--more-->

<!-- BEGIN RUBY UPDATE AUTOMATED SECTION -->
<!-- END RUBY UPDATE AUTOMATED SECTION -->

## Bug fixes and changes

<!-- Warning: Anything within the below lines will be automatically removed by the release script -->
<!-- BEGIN AUTOMATED SECTION -->

- Bugfix: AI result pane grows past the bottom of the window after dragging \[[#83506](https://community.openproject.org/wp/83506)\]
- Bugfix: Display deleted custom field journals in the Project activities \[[#78432](https://community.openproject.org/wp/78432)\]
- Bugfix: Update Automations enterprise banner to say &#39;Automations&#39; instead of &#39;Custom actions&#39; \[[#83787](https://community.openproject.org/wp/83787)\]
- Bugfix: Empty BIM viewer throws an error when focus leaves it \[[#84531](https://community.openproject.org/wp/84531)\]
- Bugfix: Ckeditor: cursor disappears as soon as we select heading  \[[#83694](https://community.openproject.org/wp/83694)\]
- Bugfix: Ckeditor: save and cancel buttons on work package description misplaced and non-responsive on first try (iOS Safari) \[[#84842](https://community.openproject.org/wp/84842)\]
- Bugfix: Demo label seeder runs on upgrades of existing instances \[[#84850](https://community.openproject.org/wp/84850)\]
- Bugfix: Create button in the top menu bar is cut off at some window widths \[[#83732](https://community.openproject.org/wp/83732)\]
- Bugfix: ActionMenu opens past its anchor near the viewport edge \[[#84720](https://community.openproject.org/wp/84720)\]
- Bugfix: Password input is not masked on Jira configuration Basic auth screen \[[#83670](https://community.openproject.org/wp/83670)\]
- Bugfix: Import fails in &quot;create relations&quot; step with UniqueViolation error \[[#83981](https://community.openproject.org/wp/83981)\]
- Bugfix: Significant performance regression in Jira import compared to 17.9 \[[#84397](https://community.openproject.org/wp/84397)\]
- Bugfix: RegexpError in GET::API::V3::WorkPackages::WorkPackagesAPI#/:version/work\_packages \[[#83612](https://community.openproject.org/wp/83612)\]
- Bugfix: @mention fails on iOS \[[#84389](https://community.openproject.org/wp/84389)\]
- Bugfix: Changing type and status in one request skips the workflow transition check \[[#84693](https://community.openproject.org/wp/84693)\]
- Bugfix: Journal cause is lost when a later change is aggregated into the same journal \[[#84694](https://community.openproject.org/wp/84694)\]

<!-- END AUTOMATED SECTION -->
<!-- Warning: Anything above this line will be automatically removed by the release script -->

## Contributions
A big thanks to our Community members for reporting bugs and helping us identify and provide fixes.
This release, special thanks for reporting and finding bugs go to Andreas Eiselt, Alfonso Mancilla.
