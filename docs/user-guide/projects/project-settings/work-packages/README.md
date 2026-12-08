---
sidebar_navigation:
  title: Work packages
  priority: 600
description: Manage work package types, categories and custom fields in OpenProject project settings.
keywords: work package type, work package category, work package custom fields
---
# Work packages 

In OpenProject, you can configure several work package–related settings individually for each project. This includes enabling work package types, assigning categories, and activating custom fields. To do so, go to _Project settings_, select _Work packages_, and open the relevant tab.

## Work package types

Under _Project settings → Work packages_, the **Types** tab shows which work package types are used in the project. For each type, a project can use the type itself, one of its variants, or not use the type at all.

<div class="glossary">

A **variant** is a version of a work package type with its own configuration, for example its own form or workflow. Variants always keep the name of their type: work packages of a variant are shown as *Bug*, *Task*, etc., and can be filtered and grouped together with all other work packages of that type.

</div>

![Types tab in the work package settings of a project in OpenProject, listing types with their variants](openproject_user_guide_project_settings_work_packages_types.png)

Each type is shown as a group, which you can expand to see its variants. The number next to the type name shows how many variants are available in this project. Labels show which configuration is currently used:

- **Base type used in this project:** The project uses the type itself.
- **Variant in this project:** The project uses this variant of the type.
- **Migrated:** The variant was created automatically during the upgrade to OpenProject 18.0. Use the **Migrated** filter at the top to show only these variants. See [Migrated variants](#migrated-variants).

### Migrated variants

Before OpenProject 18.0, work package custom fields could be activated or deactivated individually for each project. As a result, the same work package type could show different fields in different projects. Since OpenProject 18.0, custom fields are no longer activated per project. Instead, the fields of a work package are defined by the form of its type or variant.

To keep your projects working exactly as before, the upgrade to OpenProject 18.0 automatically created variants wherever a project had deactivated custom fields for a type:

- Each migrated variant contains the fields that the project used before the upgrade. Projects with the same combination of deactivated fields share one variant. If a combination occurred in only one project, the variant is project-specific.
- Migrated variants are named after their type and the fields they leave out, for example *Task without Risk probability*, and are labeled **Migrated**.
- The affected projects were switched to their migrated variant automatically. For users, nothing changes: work packages show the same fields as before, keep their values, and are still shown with the name of their type.

You can keep using a migrated variant. If it is no longer needed, for example because the project could use the type itself or another variant, [switch to that configuration](#switch-the-type-or-variant-used-in-the-project). Once no project uses a migrated variant anymore, administrators can delete it. For details, see [Migrated variants](../../../../system-admin-guide/manage-work-packages/work-package-types/#migrated-variants) in the system administration guide.

### Add or remove a type

To make another type available in the project, click **+ Type**. In the **Add type** dialog, select the type or the variant the project should use and click **Add**.

To stop using a type in the project, open the **More** (three dots) menu next to the type and select **Remove from project**. You cannot remove a type as long as there are work packages of this type in the project.

To add or remove types, you need the **Select types** permission.

> [!TIP]
> Work package types and global variants are [managed by administrators](../../../../system-admin-guide/manage-work-packages/work-package-types/) under _Administration → Work packages → Types_.

### Switch the type or variant used in the project

A project can only use one configuration per type at a time. To switch, open the **More** (three dots) menu next to the type or variant you want to use and select **Use in this project**.

Before the switch is applied, a preview shows how many work packages will use the new configuration and how the switch affects them:

- **Fields that will be removed:** Fields that the selected configuration does not include. Values of these fields are no longer visible, but they are kept. If you switch back later, they are shown again.
- **Fields that will be added:** Additional fields of the selected configuration. They are added to all relevant work packages with an empty value.
- **Work packages without transitions:** Work packages in a status from which the new workflow allows no further status changes.

Review the preview and click **Apply** to switch.

To switch variants, you need the **Manage type variants** permission.

### Add a project-specific variant

If a type allows project-specific variants, you can create a variant that is only available in this project. Click **+ Add a project-specific variant** below the variants of the type and follow the steps of the wizard.

A project-specific variant:

- is only visible and usable in the project in which it was created,
- can reuse existing forms and workflows, but cannot create new ones,
- does not affect other projects that use the same type.

To create project-specific variants, you need the **Manage type variants** permission. If the button is disabled, the type does not allow variants inside projects. In this case, please contact your administrator.

## Work package categories

In a work package form, you can use **work package categories** to classify work packages. These categories help you differentiate, filter, and group work packages by specific attributes.

You can manage work package categories specific to a project under _Project settings → Work packages → Categories_.

### Create a new work package category

Press the green **+ Category** button to create a new category for a project.

![Work package categories tab under work package module in project settings in OpenProject](openproject_user_guide_project_settings_work_packages_categories.png)

You can then name the category and choose a default **Assignee** if the work package has this category. Press the **Create** button to add the new category.

![A form to create a new work package category under project settings in OpenProject](openproject_user_guide_project_settings_work_packages_categories_new.png)

### Edit or delete a category

From the list of categories you can choose a category to edit or delete.

Press the **edit** button to make changes to a category. Press the **delete** button to delete a category.

![Edit or delete a work package category under project settings in OpenProject](openproject_user_guide_project_settings_work_packages_categories_edit_delete.png)

## Work package custom fields

Which custom fields are available in the work packages of a project is determined by the [forms](../../../../system-admin-guide/manage-work-packages/work-package-forms/) of the work package types and variants used in the project. Custom fields are **no longer** individually activated or deactivated individually for each project. To achieve the same behavior, use a project-specific variant to deactivate certain fields for that project and type.

<div class="glossary">

**Custom fields** are additional attribute fields that can be added to extend existing data fields. They can be used in various sections, including work packages, spent time, projects, versions, users, groups, time tracking activities, and work package priorities.

</div>

Under _Project settings → Work packages_, the **Custom fields** tab shows the work package custom fields that are available in the project.

![Custom fields tab in the work package settings of a project in OpenProject](openproject_user_guide_project_settings_work_packages_custom_fields.png)

To change which custom fields are available for a type in your project:

- [Switch to another variant](#switch-the-type-or-variant-used-in-the-project) whose form contains the fields you need, or [add a project-specific variant](#add-a-project-specific-variant) with a suitable form.
- Ask your administrator to [add the custom field to the form](../../../../system-admin-guide/manage-work-packages/work-package-custom-fields/#add-a-custom-field-to-a-form) used by the type or variant. Since forms can be shared, this can also affect other projects.

New work package custom fields are created by administrators in the [system administration](../../../../system-admin-guide/manage-work-packages/work-package-custom-fields/).

## Work package internal comments (Enterprise add-on)

Internal comments are enabled by default for new projects unless the system administrator changes the [instance-wide default](../../../../system-admin-guide/manage-work-packages/work-package-settings/). Projects created from a template inherit the template's setting.

To change this setting, open the **Internal comments** tab, select or clear **Enable internal comments**, and select **Save**. When the setting is enabled, users with the necessary permissions can [add internal comments](../../../activity/#internal-comments-enterprise-add-on) in the work package **Activity** tab.

![Internal comments settings in OpenProject project settings](openproject_user_guide_project_settings_work_packages_internal_comments.png)

> [!NOTE]
> Internal comments are an Enterprise add-on and can only be used with [Enterprise cloud](../../../../enterprise-guide/enterprise-cloud-guide/) or [Enterprise on-premises](../../../../enterprise-guide/enterprise-cloud-guide/). An upgrade from the free Community edition is easily possible.
