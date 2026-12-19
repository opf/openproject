---
sidebar_navigation:
  title: New project
  priority: 200
description: Choose which modules and features are enabled by default for new projects and the role given to non-admin users who create a project
keywords: new project, settings, default, modules, project settings, project notifications, project template, wiki, internal comments
---

# New project

The **New project** settings allow instance administrators to define default configuration values applied at project creation time. These settings allow you to configure:

- Whether new projects are public or private by default
- Whether the wiki is enabled for new projects
- Whether internal comments are enabled for new projects
- Which modules are enabled for new projects
- Which role is assigned to non-admin users who create a project
- Whether the project creator is notified when a project is created

To configure defaults for newly created projects, navigate to *Administration settings → Projects → New project*.

Changes made on this page apply globally to the instance and affect only projects created after the settings are saved. Existing projects and their configurations remain unchanged.

![New project settings in OpenProject administration](open_project_system_guide_new_project_settings.png)

## New project settings

The following options are available on the **Settings** tab of the New project page:

- **New projects are public by default**
  When enabled, newly created projects are marked as public by default. Public projects are visible to all users according to their global permissions.
  - **Enabled**: Projects are created as public.
  - **Disabled**: Projects are created as private and must be explicitly changed to public by a project administrator.

- **Enable wiki functionality for new projects by default**
  When enabled, the wiki is activated automatically in newly created projects.

- **Enable internal comments for new projects by default**
  When enabled, internal comments are activated automatically in newly created projects, so project managers no longer need to switch them on manually in each project. Internal comments are only visible to users with the corresponding permission.
  - **Enabled** (default): Internal comments are active in every new project.
  - **Disabled**: New projects are created without internal comments. Project administrators can still enable them in the project settings.

  This setting applies only to projects created without a template. Projects created from a template take over the configuration of the template.

  > [!NOTE]
  > Internal comments are an Enterprise add-on and are only available in OpenProject Enterprise editions.

- **Default enabled modules for new projects**
  Defines which project modules are activated automatically when a project is created.
  - Selected modules are enabled by default for all new projects.
  - Project administrators can modify module availability at any time from the project settings.

- **Role given to a non-admin user who creates a project**
  Specifies the project-level role automatically assigned to a user who creates a project and is not an instance administrator.
  - Default value: **Project admin**
  - The assigned role defines the permissions granted to the creator immediately after project creation.
  - Only roles that include the permissions to edit project attributes and to manage members are listed, so that the creator can complete the project setup.

Once you have adjusted the settings, click **Save** to apply them across the instance.

## New project notifications

The **Notifications** tab controls whether a confirmation notification is sent to the project creator when a new project is created. When enabled, the project creator receives a notification confirming successful project creation.

![New project notifications tab in OpenProject administration](open_project_system_guide_new_project_settings_notifications.png)