---
sidebar_navigation:
  title: Configure work package table
  priority: 950
description: How to configure the work package list in OpenProject.
keywords: work packages table configuration, work package table, columns, filter, group, sort
---

# Work package table configuration

| Topic                                                        | Content                                                      |
| ------------------------------------------------------------ | ------------------------------------------------------------ |
| [Add or remove columns](#add-or-remove-columns-in-the-work-package-table) | How to add or remove columns in the work package table.      |
| [Filter work packages](#filter-work-packages)                | How to filter in the work package table.                     |
| [Sort the work package table](#sort-the-work-package-table)  | How to sort within the work package table.                   |
| [Flat list, hierarchy mode and group by](#flat-list-hierarchy-mode-and-group-by) | Get to know the flat list, the hierarchy mode, the group by and the sum feature. |
| [Attribute highlighting](#attribute-highlighting)            | How to highlight certain attributes in the work package table. |
| [Save work package views](#save-work-package-views)          | How to save a new work package view and how to change existing ones. |

You can configure the work package table to display the information you need. You can add or remove columns, filter and sort work packages, and switch between a flat list, a hierarchy, and a grouped view. Save your configuration as a view to make it directly accessible from the project menu.

To open the work package table configuration, click the **More** icon (three dots) at the top right of the work package table and select **Configure view**.

![Option to configure work package table view in work packages table settings dropdown menu](openproject_user_guide_wp_settings_dropdown_menu_configure_table_option.png)

You can also click the **Settings** icon at the far right of the row listing column names to open the table configuration.

![Settings icon to open work packages table configuration](openproject_user_guide_wp_settings_configure_table_icon.png)

> [!TIP]
> The work package table can also be used with the keyboard, for example to move between cells, select work packages, and edit cells. See [Navigate work package tables](../../keyboard-shortcuts-access-keys/#navigate-work-package-tables) for all keyboard shortcuts.

## Add or remove columns in the work package table

[Open the work package table configuration](#work-package-table-configuration) and choose the **Columns** tab.

- To add columns, start typing the name of the attribute you'd like to add.
- To remove columns, click the **x** icon next to the attribute.
- To reorder columns, drag and drop the attributes.

![Work package table configuration form in OpenProject](openproject_user_guide_wp_wp_table_configuration_window.png)

Click **Apply** to update the table.

## Filter work packages

To filter the work packages in the table, click the **Filter** button at the top of the work packages view. The number next to it indicates how many filter criteria are currently applied.

![Filter button in work packages table in OpenProject](openproject_user_guide_wp_table_filter_button.png)

To add a filter criterion, select one from the drop-down list next to **+ Add filter**, or start typing to search for a specific criterion. You can add as many filter criteria as needed, including [custom fields](../../../system-admin-guide/custom-fields).

![Form to add new filters to a work package table in OpenProject](openproject_user_guide_wp_table_filter_add_new.png)

> [!TIP]
> Filtering a work package table will temporarily adjust the default work package type and status to match the values used in the filters. This ensures that newly created work packages are visible in the table.

### Filter operators

Different attributes offer different filter criteria, but most selection attributes like **Assignee** offer these:

- **is (OR)**: returns all work packages that match any one of the entered values
- **is not**: returns all work packages that do not match any of the entered values, for example to show all milestones except one
- **is not empty**: returns all work packages for which the attribute has a value
- **is empty**: returns all work packages for which the attribute does not have a value

Multi-select attributes also offer **is (AND)**, which returns all work packages that match _all_ of the entered values.

Other attributes like **Version** might offer additional criteria like _open_, _closed_ or _locked_. Required attributes might only offer _is (OR)_ and _is not_, since they cannot be empty.

Date attributes, such as start date, finish date, or date custom fields, offer additional criteria, for example:

- **on**: returns all work packages with this date
- **between**: returns all work packages with a date within the entered range. Either end can be left open.
- **on or after** (**>=**) and **on or before** (**<=**): returns all work packages with a date from or up to the entered date
- relative criteria, such as _in less than_ or _in more than_ a number of days

For attributes that include a time, such as **Created on**, **Updated on**, or date and time custom fields, **between**, **on or after**, and **on or before** let you enter an exact date and time. **on** always matches the whole day. Dates and times are interpreted in your time zone.

### Filter by text

To search for specific text in the subject, description, or comments of a work package, type your search term into the **Filter by text** field. The table updates automatically.

![Filter OpenProject work package table by text](openproject_user_guide_wp_table_filter_by_text.png)

### Filter for children and descendants of a work package

To display the work packages below specific parent work packages, use one of these filters:

- **Parent:** Shows the selected work packages together with their direct children.
- **Descendants of:** Shows all work packages below the selected work packages across all hierarchy levels (children, grandchildren, and so on). It is not possible to limit this filter to a specific hierarchy level.

Enter one or more work packages and press **Enter**. If the selected work packages have no children or descendants, no results are shown.

![Filter to include all descendants of a work package in a work package table in OpenProject](openproject_user_guide_wp_table_filter_by_descendands_of.png)

### Include/exclude work packages from a specific project or subproject

It is possible to display work packages from multiple projects. To include or exclude work packages from specific projects, click the **Include projects** button at the top of the work package table view. On small screens, the button only shows its icon and the number of included projects. From there, you can select or deselect the projects and sub-projects you want to include.

Portfolios and programs are marked with their own icon and label, so you can tell them apart from projects.

To automatically include all sub-projects for each selected project, check the **Include all sub-projects** box at the bottom of the dialog.

![Include projects dialog in a work package table in OpenProject, with portfolios and programs marked by their own icons](openproject_user_guide_wp_table_include_sub_projects.png)

To view all work packages across all projects, you can either select all projects manually or use the [global work package tables](../../projects/project-lists/#global-work-package-tables).

### Filter for assignees or assigned groups

There are several options to filter for the assignee of a work package:

- **Assignee:** Work packages where the specified user or group is set as assignee.
- **Assignee or belonging group:**
  - When filtering for a user: Work packages assigned to this user and to any group the user belongs to.
  - When filtering for a group: Work packages assigned to this group and to any of its users.
- **Assignee's group:** Work packages assigned to a user from this group.
- **Assignee's role:** Work packages assigned to users with the specified project role.

![Filter a work package table by work package assignee](openproject_user_guide_wp_table_filter_by_assignee.png)

### Filter for attachment file name and content

You can filter work packages not only by their text, but also by the file names or contents of their attachments. Use the filter **Attachment file name** or **Attachment content**, select **contains** or **does not contain**, and enter the text you are looking for.

![Filter a work package table by attachment file name in OpenProject](openproject_user_guide_wp_table_filter_by_attachment_name_options.png)

### Filter for project phases and phase gates

To show the work packages of specific stages of your project, use the **Project phase** filter and select the relevant phases. To see how work packages are distributed across phases, you can also [group the table](#flat-list-hierarchy-mode-and-group-by) by project phase.

![Work packages grouped by phase in OpenProject](openproject_user_guide_wp_table_project_phases_displayed_grouped_by_phase.png)

> [!TIP]
> The project phase can only be assigned if the **Project phase** attribute is part of the [form](../../../system-admin-guide/manage-work-packages/work-package-forms/) used by the work package type in your project.

## Sort the work package table

### Automatic sorting of the work package table

By default, the work package table is sorted by work package ID. If your OpenProject instance uses project-based work package identifiers (for example, `PROJ-123`), sorting by **ID** is performed first by project identifier and then by sequence number.

To change the sorting, open the [work package table configuration](#work-package-table-configuration) and select the **Sort by** tab. You can sort by up to three attributes, either ascending or descending. Click **Apply** to update the table.

![Sorting criteria in work package configuration in OpenProject](openproject_user_guide_wp_wp_table_configuration_sort_by.png)

> [!NOTE]
> If the hierarchy mode is activated, all filtered table results are augmented with their ancestors. Therefore, the results may differ if you sort in a flat list or in hierarchy mode.

### Manual sorting of the work package table

You can sort the work package table manually, using the icon with the three dots on the left of each work package to drag and drop it.

Alternatively, you can move work packages without drag and drop: right-click a work package, select **Move to position**, and then choose **Move to top**, **Move up**, **Move down**, or **Move to bottom**.

The **Move to position** option is only available if:

- the table is sorted manually in ascending order and drag and drop is possible in the table,
- you have the permission to change the order of the view,
- in grouped or hierarchy tables, all selected work packages belong to the same group or have the same parent.

Moving a work package will change its attributes, depending on the kind of table displayed, e.g. hierarchy changes or priority.

To keep the sorting, [save the work package view](#save-work-package-views).

## Flat list, hierarchy mode and group by

You have three different options to display results in the work package table:

- A **Flat list** (default), which contains all work packages in a list regardless of their parent-child relations.
- A **Hierarchy**, which displays the filtered results within their parent-child relations.
- **Group by**, which groups the table according to a defined attribute.

To switch between them, open the [work package table configuration](#work-package-table-configuration), select the **Display settings** tab, choose how to display the work packages, and click **Apply**.

![Display settings in work package table configuration in OpenProject](openproject_user_guide_wp_table_display_settings.png)

When you group the work package table by an attribute or by project, a **button to collapse groups** is shown. Use it to quickly collapse or expand all groups at the same time. Find out how to use this feature for a [quick overview of several projects](../../gantt-chart/#aggregation-by-project) at once.

![Collapse all button in OpenProject work packages table](openproject_user_guide_wp_table_collapse_all_button.png)

### Display sums in work package table

To display the sums of eligible work package attributes, select **Display sums** in the **Display settings** tab. The sums of **Work**, **Remaining work**, **% Complete**, and custom fields of the type Integer or Float are then shown at the bottom of the work package table. If you group the table, sums are shown for each group.

![Example of sums for Work, Remaining work and % Complete shown in a work package table in OpenProject](openproject_user_guide_wp_table_display_sums.png)

## Attribute highlighting

You can highlight attributes in the work package table to see important information at a glance. Open the work package table configuration and select the **Highlighting** tab.

The following attributes can be highlighted in the table:

- Priority
- Status
- Finish date

![Highlighting settings in work package configuration table in OpenProject](openproject_user_guide_wp_table_configuration_highlighting.png)

![Attribute highlighting applied to a work package table in OpenProject](openproject_user_guide_wp_table_highlighting_on.png)

You can also highlight entire rows by **Priority** or **Status**.

![Highlighting of an entire row in work packages table is activated in OpenProject](openproject_user_guide_wp_table_highlighting_row_on.png)

The highlighting colors are configured in the system administration, for [priorities](../../../system-admin-guide/manage-work-packages/work-package-priorities/#edit-or-remove-work-package-priority) and for [statuses](../../../system-admin-guide/manage-work-packages/work-package-statuses/#edit-reorder-or-remove-a-work-package-status).

## Save work package views

When you have configured your work package table, you can save it as a view to access it again and share it with your team.

Click the **More** icon (three dots) at the top right of the work package table and select **Save as...**

![Button to save a work package table configured view](openproject_user_guide_wp_table_save_as.png)

Enter a **Name** for the view and choose:

- **Public:** Makes the view accessible to other users of this project.
- **Favorited:** Adds the view to your favorite views in the work packages menu.

Click **Save**.

![Form to save a configured work package table view in OpenProject](openproject_user_guide_wp_table_save_as_form.png)

The view is then shown in the work packages menu under **Favorite views** or, if it is public, under **Public views**.

![Favorited view in work package module menu](openproject_user_guide_wp_favorited_view_saved.png)

> [!NOTE]
> The collapse status (collapsed or expanded groups) cannot be saved.

### Change saved work package views

If you make changes to a saved view, for example change a filter, click the **Save** (disk) icon next to the title of the view to apply the change to the saved view.

![Save icon next to work package table name in OpenProject](openproject_user_guide_wp_view_save_icon.png)

To save the changes as a new view instead, select **Save as...** as described [above](#save-work-package-views).

> [!IMPORTANT]
> You can't change the default "All open" view, so the disk icon has no effect there. To keep your changes, save them as a new view (private or public).
