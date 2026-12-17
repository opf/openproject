---
sidebar_navigation:
  title: Work packages
  priority: 870
description: Find out about work packages in OpenProject
keywords: work packages, tickets
---

# Work packages

<div class="glossary">

**Work packages** are items in a project (such as tasks, features, risks, user stories, bugs, change requests). A work package captures important information and can be assigned to project members for execution.

</div>

Work packages have a **type**, an **ID**, a **subject** and may have various additional attributes, such as **status**, **assignee**, **priority**, **due date**.

<div class="glossary">
**Work package ID** is a unique identifier assigned to a newly created work package. By default, OpenProject uses an instance-wide numerical sequence (for example, `#12345`). Administrators can alternatively enable project-based identifiers, which combine a project identifier with a sequential number (for example, `PROJ-123`).

Work package identifiers cannot be edited manually and remain associated with the work package throughout its lifecycle.

</div>

<div class="glossary">

**Types** are the different items a work package can represent, such as task, feature, bug, phase, milestone. The work package types can be configured in the system administration.

</div>

> [!TIP]
> The same type can look different from project to project. For example, a *Bug* may show other fields or statuses in one project than in another, because administrators can adapt a type to the needs of individual projects. If a field or status you expect is missing, please contact your project administrator.

Work packages can be displayed in a projects timeline, e.g. as a milestone or a phase. In order to use the work packages, the work package module has to be activated in the project settings.

## Overview

| Topic                                                        | Content                                                      |
| ------------------------------------------------------------ | :----------------------------------------------------------- |
| [Work packages views](work-package-views)                    | What is the difference between the work packages views: table view, split screen view, details view? |
| [Create a work package](create-work-package)                 | How to create a new work package in OpenProject.             |
| [Set and change dates and duration](set-change-dates)        | How to set and change the start date, finish date and duration of a work package. |
| [Baseline comparison](baseline-comparison)                   | How to track work package changes over time.                 |
| [Share work packages with external users (Enterprise add-on)](share-work-packages) | How to share work package with users or group outside of your project. |
| [Edit work package](edit-work-package)                       | How to edit a work package in OpenProject.                   |
| [Automatic subjects for work package (Enterprise add-on)](automatic-subjects) | How to use automatically generated work package subjects in OpenProject. |
| [Duplicate, move, delete](duplicate-move-delete)             | How to copy, move, delete a work package.                    |
| [Work package table configuration](work-package-table-configuration) | How to configure the work package table (columns, filters, group by, etc.). |
| [Export work packages](exporting)                            | How to export work packages for other tools such as Microsoft Excel. |
| [Import work packages](importing)                            | How to create many work packages at once from a CSV file.    |
| [Work package relations and hierarchies](work-package-relations-hierarchies) | How to create work package relations and hierarchies.        |

<video src="https://openproject-docs.s3.eu-central-1.amazonaws.com/videos/OpenProject-Work-Packages.mp4"></video>
