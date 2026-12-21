---
sidebar_navigation:
  title: Jira migration
  priority: 959
description: Learn how to migrate from Jira to OpenProject. Explore the Jira migration framework, discover the Jira Migrator and prepare your transition to open source.
keywords: Jira migration, migrate from Jira to OpenProject, Jira migration guide, Jira Data Center migration, Jira Server migration, Jira Migrator, Jira data migration, Jira migration framework, open source Jira alternative
---

# Migrate from Jira to OpenProject

Are you planning to migrate from Jira to OpenProject? This guide helps you prepare, plan and test your migration to OpenProject, an open-source project management software available as a self-hosted and cloud solution.

Whether you are preparing for the end of life of Jira Data Center or transitioning to an open-source project management solution, OpenProject provides documentation and tools to support your migration.

## How to migrate from Jira to OpenProject

Migrating from Jira involves more than transferring project data. It also requires evaluating your existing configuration, workflows, permissions and organizational requirements.

To prepare for your migration, familiarize yourself with the migration process, review the supported data and test the import in a dedicated environment.

The following guides will help you through the different stages of your Jira migration.

| Topic                                                   | Description                                                  |
| ------------------------------------------------------- | ------------------------------------------------------------ |
| [Jira migration framework](./jira-migration-framework/) | Learn how to plan, prepare and execute your organization's transition from Jira to OpenProject. |
| [Jira Migrator](./jira-migrator/)                       | Learn how to configure and use the Jira Migrator to import your Jira data into OpenProject. |
| [Jira migration FAQ](./faq/)                            | Find answers to frequently asked questions about migrating from Jira to OpenProject. |
| [Combined Confluence & Jira migration](./combined-confluence-and-jira-migration/) | Learn how to preserve links between Jira issues and Confluence pages when migrating to OpenProject and XWiki. |

## Import Jira data into OpenProject

The Jira Migrator is an import tool integrated into OpenProject. It enables administrators to transfer supported data from Jira Server and Jira Data Center instances to OpenProject, including projects, issues, attachments, comments and selected custom fields.

For detailed information about supported Jira versions, available data, technical requirements and current limitations, see the [Jira Migrator documentation](./jira-migrator/).

**Important:** The Jira Migrator is currently in beta and under active development. We recommend using it in test environments only.

## Further resources

- [Getting started with OpenProject](../getting-started/)
- [OpenProject user guide](../user-guide/)
- [System admin guide](../system-admin-guide/)
- [Installation and operations guide](../installation-and-operations/)