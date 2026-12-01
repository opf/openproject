---
sidebar_navigation:
  title: General
  priority: 800
description: Work package general settings in OpenProject.
keywords: work package settings, work package configuration
---
# Work package settings

To change basic settings for work package tracking in OpenProject, navigate to **Administration → Work packages → General**.

![General work package settings in OpenProject administration](openproject_system_guide_work_package_settings.png)

You can adjust the following:

1. **Allow cross-project work package relations**, i.e. that work packages created in one project can have relations to work packages in another project, for example parent-children work packages.
2. **Display subprojects work packages in main projects** by default. This way the work packages of subprojects will always be visible in the main project if a user has the corresponding role in the subproject to see work packages.
3. **Use current date as start date for new work packages**. This way the current date will always be set as a start date if you create new work packages. Also, if you copy projects, the new work packages will get the current date as start date.
4. **Enable internal comments for new projects by default** is selected on fresh installations and after upgrading to OpenProject 18.0. Clear this checkbox to disable [internal comments](../../../user-guide/activity/#internal-comments-enterprise-add-on) by default for new projects created without a template. Projects created from a template inherit the template's setting. Internal comments require the Enterprise add-on.
5. **Default highlighting mode** defines which should be the default [attribute highlighting](../../../user-guide/work-packages/work-package-table-configuration/#attribute-highlighting) mode, e.g. to highlight the following criteria in the work package table. The options include: 
   - Highlight attribute(s) inline
   - No highlighting
   - Entire row by Status
   - Entire row by Type
   - Entire row by Priority

6. Customize the appearance of the work package lists to **define which work package attributes are displayed in the work package lists by default and in what order**.

Do not forget to save your changes with the **Save** button at the bottom.
