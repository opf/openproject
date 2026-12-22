---
sidebar_navigation:
  title: Jira Migrator
  priority: 90
description: Step-by-step guide for migrating from Jira Server and Data Center to OpenProject using the Jira Migrator. Supported data types, limitations, and best practices for a successful migration.
keywords: Jira, Jira Migrator, Jira migration, Jira Server, Jira Data Center, Import tool, Migration, Migration guide 
---

# Jira Migrator

Last edited on: December 18, 2026.

The Jira Migrator is an import tool integrated into OpenProject that enables administrators to import supported data from Jira Server and Jira Data Center into OpenProject.

This guide explains how to prepare your OpenProject instance, configure the connection to Jira, select projects for migration, run an import and review the imported data.

For information on planning your overall migration from Jira to OpenProject, see the [Jira migration guide](../).

> [!WARNING]
> The Jira Migrator is currently in beta and under active development. Use it in test environments only. Supported data and migration capabilities may change with each OpenProject release.

For answers to common questions, see the [Jira migration FAQ](../faq/).

Take a look at this video introducing the Jira Migrator.

![Video of the Jira Migrator showing how to migrate from Jira to OpenProject](https://openproject-docs.s3.eu-central-1.amazonaws.com/videos/OpenProject_Jira_Migrator.mp4)

## Purpose of the Jira Migrator

With the [end of life for Jira Data Center](https://www.openproject.org/blog/jira-alternative-end-of-data-center/), many organizations are evaluating [OpenProject as a secure, open-source, and self-hosted alternative for project management and collaboration](https://www.openproject.org/alternative-atlassian-jira-data-center/).

> [!WARNING]
> This feature is under active development. Please only use it in test setups. We inform you about our progress and our recommendations when you can use it in production setups.

## Data covered by the Jira Migrator

The Jira Migrator is currently in beta and supports the following data:

- Projects
- Project identifiers
- Project versions
- Project components (as categories)
- Sprints and sprint assignments (requires Jira Software, see [Sprints and agile data migration](./sprints-and-agile-data/))
- Issues
- Issue identifiers
- Issue descriptions, history, watchers, labels, comments, and attachments
- Inline images in descriptions and comments
- Parent-child relationships (sub-tasks)
- Story points, rounded up to whole numbers
- Issue links (blocks, relates to, duplicates, etc.)
- Logged work (worklogs) as time entries
- A subset of custom fields (see [Custom fields migration](./custom-fields/))
- Involved users and groups (see [Users, groups, roles and permissions](./users-groups-permissions/))
- The reporter of an issue, in a new optional **Reporter** field on work packages (read-only)
- Statuses
- Types

See [the field mapping reference](./field-mapping/) for details.

> [!IMPORTANT]
> The Jira Migrator does not carry over Jira's access restrictions on individual items. Issues with a Security Level are imported as regular work packages, comments restricted to a role or group are imported as regular comments, and worklogs restricted to a role or group are imported as regular time entries. After the import, they are visible to everyone who can see work packages, comments or time entries in the project. This includes all users who receive the automatically created **JiraMember** role. Check whether you use these restrictions before migrating, see the [Pre-Migration checklist](./pre-migration-checklist/).

## Data not yet covered by the Migrator

### Coming soon

- Project-specific custom fields
- Security Level
- Configuration & Mapping options

### Coming later

- Permissions
- Workflow migration
- Plug-in migration

See [the field mapping reference](./field-mapping/) for details.

## Supported Jira versions

- We support Jira Server/Data Center versions 8.x, 9.x, 10.x and 11.x.
- Jira 8 requires basic auth instead of a personal access token.
- Cloud instances are **not** supported at this time.

For other versions, the [connection check](#connection-check) shows a warning.

## Import preparation

### Prepare a backup

Imports change your OpenProject configuration. After the import you will have the opportunity to review the changes.
While in review, you have the option to revert or approve the import. After approving the import, reverting will no longer be possible.
Therefore, please make sure that you have [a backup of your OpenProject instance](../../system-admin-guide/backup) before proceeding.

### Set up the API connection

Navigate to _Administration → Import_. To create a new import configuration, click the **+ Jira configuration** button.

> [!IMPORTANT]
> To start an import, you need to activate project-based semantic identifiers on the OpenProject side first. If not yet active, you will see a warning banner. 

![Jira importer settings under OpenProject administration](openproject_admin_import_jira_import_initial.png)

Provide the following details:

- A name for the import configuration
- Your Jira URL
- An authentication method:
  - **Personal access token (PAT)**, recommended. The migration tool requires a token with admin permissions. Otherwise, you will get a 403 error during the import process.
  - **Basic auth** with the username and password of a Jira administrator. Use basic auth for Jira 8, or if your Jira instance is configured behind a proxy.

The Jira user must also be a member of every Jira project you want to migrate. Only projects the user is a member of can be selected as import scope.

> [!IMPORTANT]
> Admin permissions are not enough to import sprints. The token user must also be able to see the Scrum boards of the projects you import, which in Jira depends on the sharing of each board's filter. Sprints the token user cannot see in Jira are skipped, and their issues are imported without a sprint. See [Sprints (Jira Software)](./pre-migration-checklist/#sprints-jira-software) for all requirements.

Optionally, select **Exclude resolution fields for this configuration** if you do not want to import Jira's resolution and resolution date. See [Field mapping](field-mapping/) for how these fields are imported otherwise.

### Connection check

Click **Test Connection** in the _Connection check_ panel next to the form to check the values in the form before you save them. Nothing is saved by this check.

![Define new Jira import in OpenProject administration](openproject_admin_import_jira_import_new_config.png)

The panel shows the result as a report with three groups of checks:

| Group         | Check                 | What it verifies                                                          |
|---------------|-----------------------|---------------------------------------------------------------------------|
| Configuration | Jira URL              | The URL starts with `http://` or `https://`.                              |
| Configuration | Credentials           | The credentials of the chosen authentication method are filled in.        |
| Jira server   | Server reachable      | OpenProject can reach a server at the URL.                                |
| Jira server   | Credentials accepted  | Jira accepts the credentials.                                             |
| Jira server   | Responds as Jira      | The server answers with Jira's server information.                        |
| Jira server   | Supported version     | The Jira version is one of the supported versions.                        |
| Jira server   | Authentication method | The authentication method works with this Jira version.                   |
| Authorization | Jira administrator    | The Jira user behind the credentials is a Jira administrator.             |

The checks after a failed check are skipped, and the groups after a failed group do not run.

A check can also end with a warning. A warning does not stop the other checks, and you can continue at your own risk. _Supported version_ warns when the Jira version is not supported or cannot be determined, or when the server is Jira Cloud.

When you save a new configuration, or change the URL, the authentication method or the credentials of an existing one, OpenProject saves it and then runs the same checks. The result is stored and shown in the panel. If a check fails or warns, the configuration stays saved and a dialog names the check. Click **Fix configuration** to stay on the form, or **Continue anyway** to go to the configuration. Fetching data fails until no check fails.

When an import run checks the available data, it runs the same checks first, and the result is stored. If a check fails, no data is fetched. Fix any failed checks shown in the side panel, then click **Retry** to run the checks again. If a check only warns, the data is fetched.

A failed check shows one of these error codes:

| Error code                          | What to do                                                                                     |
|-------------------------------------|------------------------------------------------------------------------------------------------|
| `ERR_INVALID_URL`                   | Enter a URL that starts with `http://` or `https://`.                                          |
| `ERR_PERSONAL_ACCESS_TOKEN_MISSING` | Enter a personal access token.                                                                 |
| `ERR_BASIC_AUTH_USERNAME_MISSING`   | Enter the username for basic auth.                                                             |
| `ERR_BASIC_AUTH_PASSWORD_MISSING`   | Enter the password for basic auth.                                                             |
| `ERR_SSRF_FILTERED`                 | The Jira host resolves to a private IP address. See the note below.                            |
| `ERR_SSL_ERROR`                     | Check that the Jira certificate is valid and trusted by OpenProject.                           |
| `ERR_TIMEOUT`                       | Jira did not answer in time. Check the URL, and that OpenProject can reach the Jira server.    |
| `ERR_UNREACHABLE`                   | Jira could not be reached. Check the URL, and that OpenProject can reach the Jira server.      |
| `ERR_NOT_FOUND`                     | The server at the URL has no Jira API. Check the URL.                                          |
| `ERR_INVALID_RESPONSE`              | The server at the URL did not answer with JSON. Check the URL.                                 |
| `ERR_NOT_JIRA`                      | The server at the URL did not answer like Jira. Check the URL.                                 |
| `ERR_API_ERROR`                     | Jira answered with an unexpected HTTP status. Check the URL and that Jira is running.          |
| `ERR_BASIC_AUTH_REQUIRED`           | Jira 8 does not work with a personal access token. Use basic auth instead.                     |
| `ERR_UNAUTHORIZED`                  | Check that the credentials are correct and have not expired.                                   |
| `ERR_FORBIDDEN`                     | If basic auth is disabled in Jira, use a personal access token instead.                        |
| `ERR_NO_APPLICATION_ACCESS`         | Use the credentials of a Jira administrator who has application access.                        |
| `ERR_CAPTCHA_CHALLENGE`             | Log in to Jira in a browser as this user to solve the CAPTCHA, then run the check again.       |
| `ERR_NOT_ADMINISTRATOR`             | Use the credentials of a Jira administrator.                                                   |
| `ERR_UNEXPECTED_ERROR`              | Jira answered in a way OpenProject did not expect. Check that the URL points to Jira.          |

A check with a warning shows one of these warning codes:

| Warning code              | What it means                                                                                |
|---------------------------|----------------------------------------------------------------------------------------------|
| `WRN_UNSUPPORTED_VERSION` | The Jira version is not supported. The import might not work as expected.                    |
| `WRN_UNKNOWN_VERSION`     | OpenProject could not determine the Jira version. The import might not work as expected.     |
| `WRN_JIRA_CLOUD`          | The server is Jira Cloud, which is not supported yet. The import might not work as expected. |

> [!IMPORTANT]
> If your Jira instance is hosted on a private or internal network (e.g., a corporate intranet), the connection check fails with `ERR_SSRF_FILTERED`, because OpenProject blocks outbound requests to non-public IP addresses by default. This is a security measure to prevent SSRF attacks. To allow connections to internal IP addresses, configure the `OPENPROJECT_SSRF__PROTECTION__IP__ALLOWLIST` environment variable and restart OpenProject. See [SSRF protection](../../installation-and-operations/configuration/ssrf-protection/) for details.

![Connection check report for a Jira configuration](openproject_admin_import_jira_import_new_config_test.png)

Click **Add configuration** to proceed to the import runs overview. Initially, no import runs will be listed.

## Import run

You can import different sets of data with each import run. It is possible to undo an import run while it is in review mode, but not after approving.

![Empty import runs overview after creating a Jira import configuration](openproject_admin_import_jira_import_new_config_import_run_button.png)

Click **Import run** to start a new import.

### Check available data

In the _Get base data_ section, click **Check available data** to retrieve metadata from your Jira instance.

![Checking available Jira data for import](openproject_admin_import_jira_import_check_data.png)

Once fetched, you will see which data can and cannot be imported. Click **Continue to scope selection**.

### Configure import

![Overview of available and unavailable Jira data for import](openproject_admin_import_jira_import_data_fetched.png)

### Select scope

Next, select the projects you want to import. Click the **Select projects to import** button.

In the modal dialog that appears, choose one or more projects and confirm by clicking **Select**.

![Project selection modal showing available Jira projects](openproject_admin_import_jira_import_select_projects_modal.png)

Click **Continue** to carry on with the import process or add more projects to the scope. 

![Project scope defined in the Jira import workflow](openproject_admin_import_jira_import_continue_import_button.png)

Data to be imported will be listed. 

### Start import

Click **Start import** to begin the import process.

![Start import button in Jira import workflow](openproject_admin_import_jira_import_start_import_button.png)

A warning dialog will appear. Confirm that you understand the limitations (e.g., incomplete feature coverage, recommendation to avoid production use, and the need for backups). Select _I understand and have a backup_ and click **Start import**.

![Warning dialog before starting Jira import](openproject_admin_import_jira_import_warning_banner.png)

During import, Jira wiki markup is automatically converted to OpenProject’s Markdown format. The import progress will be visible.

![Import progress shown during data import from Jira to OpenProject using Jira Migrator](openproject_admin_import_jira_import_progress.png)

> [!TIP]
> If a user already exists in OpenProject from a previous import, they will not be duplicated.

### Review import

After the import completes, the data is available in _review mode_. You can:

- Inspect imported projects and work packages
- Validate data integrity
- Decide whether to approve or revert the import

![Example of an imported work package in review mode](openproject_admin_import_jira_import_imported_work_package_example.png)

### Approve or revert the import

To proceed, choose one of the following actions: **Approve import** or **Revert import**. To leave the import in review mode, click **Close**. You can return to the import at a later point.

![Approve or revert import buttons in review mode](openproject_admin_import_jira_import_approve_or_revert_import_buttons.png)

#### Approve import

- Activates newly created users
- Makes imported data permanent
- Disables the option to revert the import

A confirmation warning will be shown before proceeding.

![Confirmation dialog for approving import](openproject_admin_import_jira_import_proceed_import_warning_banner.png)

#### Revert import

- Removes the data created during the current import run. Types, statuses, priorities and labels created by the run are kept if they are used outside the import in the meantime. Changes to existing objects that the run reused (for example the "Jira import" group added to an existing type's form, or group memberships of existing users) are not undone.
- Does not affect data from previous import runs

A confirmation warning will also be shown.

![Confirmation dialog for reverting import](openproject_admin_import_jira_import_revert_import_warning_banner.png)

> [!NOTE]
> During review mode, any newly created users remain locked until the import is approved.

### Close an import in review mode

You do not need to approve or revert an import immediately after reviewing it.

Click **Close** to leave the import in **review mode** and return to it later. Closing the view does not approve, revert, or otherwise change the imported data.

The import remains listed with the **Review mode** status. You can reopen it from the import runs overview at any time and continue the review.

> [!NOTE]
> Newly created users remain locked for as long as the import is in review mode. They are activated only when the import is approved.

## Imports overview

Navigate to *Administration → Import → Jira Migrator* to see an overview of all Jira import configurations.

Each configuration represents a connection to a Jira instance. From this overview, you can:

- Add a new Jira configuration
- View existing configurations
- Open the import runs for a configuration
- Edit an existing configuration

To access the available actions for a configuration, click the **More (...)** icon at the end of the corresponding row. You can then select:

- **Open runs** to view all import runs for this configuration
- **Edit configuration** to change the Jira connection settings

You can also click the **configuration name** to open its import runs directly.

![Jira Migrator configurations overview in OpenProject administration](openproject_admin_import_jira_migrator_configurations_overview.png)

### Import runs overview

Opening a configuration displays all import runs associated with it.

The table provides an overview of the runs and their current status, such as:

- **Review mode**: the import has completed and is waiting to be approved or reverted
- **Completed**: the import has been approved and its changes are permanent
- **Reverted**: the changes made by the import run have been reverted

Use the **…** (three dots) icon at the end of a row to access the available actions for that import run.

![Overview of Jira import runs and their current status](openproject_admin_import_jira_import_runs_overview.png)

### Edit an import run

Select **Edit run** from the actions menu of an import run to open its details.

The import details show the selected scope, imported data, completed steps, and the current state of the import.

If the import is still in **Review mode**, you can continue reviewing the imported data and then **approve** or **revert** the import.

For more information about these actions, see [Approve or revert the import](#approve-or-revert-the-import).

### View run history

You can open the history of an import run by clicking **Open run history** on the right side of the import details page.

The run history provides a chronological overview of changes to the import run. The table contains the following information:

- **From → To**: the status transition
- **Created on**: when the transition occurred
- **Metadata**: additional information associated with the transition

![History of a Jira import run showing status changes and metadata](openproject_admin_import_jira_import_run_history.png)

### View import logs

Import runs are processed by background workers. See [Displaying and filtering log files](../../installation-and-operations/operation/monitoring/#displaying-and-filtering-log-files) to find their logs.

Each log line of an import run is tagged with `jira_import_id`, the last number in the URL of the run's page. Filter by it to follow one run, for example `jira_import_id:42`. The run ends with `Import finished in <duration>` or `Import failed in stage <number> after <duration>`.

Log levels:

- `error`: what made the import fail, including the issue or object that caused it
- `warn`: data that was skipped or changed while the import continued
- `info` (default): import progress, such as each stage and job starting and finishing
- `debug`: every imported object. This produces a lot of output, so [raise the log level](../../installation-and-operations/operation/monitoring/#raising-the-log-level) to `debug` only while investigating.


## Best practices for Jira migrations

Always test the import with a test instance of OpenProject before you migrate production data. The following pages support you in planning and carrying out your migration:

- [Pre-migration checklist](./pre-migration-checklist/) and [post-migration checklist](./post-migration-checklist/): technical steps in Jira and OpenProject before and after an import
- [Organizational checklists](../jira-migration-framework/checklists/): decisions, acceptance, go-live, rollback and archiving
- [Jira migration framework](../jira-migration-framework/): structured approach for large migrations with many projects and teams

For small migrations with only a few projects, the checklists are usually sufficient.


## Current status and next steps of the Jira Migrator

You can follow the progress of OpenProject's [Jira migration stream](https://community.openproject.org/projects/jira-migration) and provide feedback.
