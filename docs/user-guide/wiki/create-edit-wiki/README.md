---
sidebar_navigation:
  title: Create and edit wiki pages
  priority: 799
description: Create and edit wiki pages in OpenProject.
keywords: create wiki, edit wiki
---

# Create and edit a wiki page

In OpenProject, you can create and edit wiki pages together with your team to document important project information. This page explains how to create, edit, organize, and manage wiki pages.

| Feature                                                    | Documentation                                 |
| ---------------------------------------------------------- | --------------------------------------------- |
| [Create a new wiki page](#create-a-new-wiki-page)          | How to create the first and further wiki pages. |
| [Edit a wiki page](#edit-a-wiki-page)                      | How to make changes to an existing wiki page. |
| [Manage a wiki page](#manage-a-wiki-page)                  | Overview of all options in the **More** menu of a wiki page. |
| [Change the page hierarchy](#change-the-page-hierarchy)    | How to organize wiki pages in a hierarchy.    |
| [Watch a wiki page](#watch-a-wiki-page)                    | How to watch a wiki page.                     |
| [Lock a wiki page](#lock-a-wiki-page)                      | How to lock and unlock a wiki page.           |
| [Rename a wiki page](#rename-a-wiki-page-title)            | How to rename a wiki page.                    |
| [Show wiki page history](#show-wiki-page-history)          | How to view changes to a wiki page.           |
| [Print a wiki page](#print-a-wiki-page)                    | How to print a wiki page.                     |
| [Export a wiki page](#export-a-wiki-page)                  | How to export a wiki page.                    |
| [Delete a wiki page](#delete-a-wiki-page)                  | How to delete a wiki page.                    |

## Create a new wiki page

> [!TIP]
> If you do not see the **Wiki** module in your project menu, first [enable the project wiki](../../projects/project-settings/project-wiki).

### Create the first wiki page

When you open the **Wiki** module in a project that does not have any wiki pages yet, the form to create the first page opens directly. The **Title** is prefilled with the name of the wiki.

### Create further wiki pages

To create another wiki page, click **+ Wiki page** at the bottom of the wiki sidebar. Alternatively, open the **More** (three dots) menu of a wiki page and select **Create new wiki page**. In both cases, the current page is preselected as the parent page.

### Fill in the form

1. Enter or adjust the **Title**.
2. Optionally, select a **Parent page**. Select **-- No parent page --** to create the page on the top level.
3. Add the page content. You can format the content using the editor toolbar. For more information, see the [rich text editor](../../wysiwyg/) guide.
4. Optionally, enter a **Comment** describing your changes. The comment is only visible in the wiki page history.
5. To add files, drag and drop them into the **Attachments** area on the right or click **Attach files**. You can also paste images directly into the editor.
6. Click **Create**.

![Form to create a new wiki page in OpenProject with title, parent page, editor, comment, and attachments](openproject_user_guide_create_wiki_page_form.png)

OpenProject confirms the creation and opens the new page.

> [!TIP]
> If your administrator has set up the [AI Text Assistant](../../../system-admin-guide/ai/text-assistant/), you can use it in the editor toolbar to proofread, rewrite, or structure the content of the page.

## Edit a wiki page

To edit a wiki page, open the page and click **Edit**.

![Edit button and More menu of a wiki page in OpenProject](openproject_user_guide_edit_wiki_page_button.png)

The page opens in the same form that is used to create a page. Make your changes and click **Save**.

> [!TIP]
> Changes are automatically saved locally while you edit. If you accidentally leave the page or cannot save due to a technical issue, you can restore the latest local version from the editor toolbar.

![Restore local changes in the wiki editor](openproject_user_guide_wiki_autosave_icon.png)

## Manage a wiki page

All further options for a wiki page are available in its **More** (three dots) menu next to the **Edit** button:

- **Create new wiki page:** [Create a new page](#create-further-wiki-pages) below the current page.
- **Watch** or **Unwatch:** [Receive notifications](#watch-a-wiki-page) about changes to the page.
- **Lock** or **Unlock:** [Prevent other users from editing](#lock-a-wiki-page) the page.
- **Rename:** [Change the title](#rename-a-wiki-page-title) of the page.
- **Change parent page:** [Move the page](#change-the-page-hierarchy) within the wiki hierarchy.
- **History:** [View previous versions](#show-wiki-page-history) of the page.
- **Configure menu item:** [Add the page to the project menu](../wiki-navigation/#add-a-wiki-page-to-the-project-menu) or remove it from there.
- **Table of contents:** Show a list of all pages of the wiki.
- **Print:** [Print the page](#print-a-wiki-page).
- **Export:** [Export the page](#export-a-wiki-page).
- **Delete:** [Delete the page](#delete-a-wiki-page).

![More menu of a wiki page in OpenProject](openproject_user_guide_wiki_more_menu.png)

### Change the page hierarchy

You can organize your wiki by creating a hierarchy of pages and sub-pages.

To move a page, open its **More** menu and select **Change parent page**, or edit the page and select a different **Parent page**. To move a page to the top level, select **-- No parent page --**.

Child pages are displayed beneath their parent page in the wiki sidebar. Pages on the same level are ordered alphabetically.

### Watch a wiki page

To receive notifications when a wiki page is updated, open its **More** menu and select **Watch**. To stop receiving notifications, select **Unwatch** in the same menu.

You will receive notifications according to your notification settings whenever the page is updated.

### Lock a wiki page

To prevent other users from editing a wiki page, open its **More** menu and select **Lock**. To allow editing again, select **Unlock**.

### Rename a wiki page title

To rename a wiki page, open its **More** menu and select **Rename**.

Enter the new page title. Optionally, select **Redirect existing links** so that links to the old page title continue to work. Click **Rename**.

![Rename wiki page dialog](openproject_user_guide_wiki_renaming_form.png)

You can also rename a page by changing its **Title** when you edit the page.

### Show wiki page history

To view previous versions of a wiki page, open its **More** menu and select **History**.

![Wiki page history in OpenProject](openproject_user_guide_wiki_history.png)

The history shows who changed the page, when it was changed, and any comments that were added. Select two versions and click **View differences** to compare them.

> [!NOTE]
> Comparing consecutive versions provides the clearest overview of changes. Multiple edits made by the same user within five minutes are automatically merged into a single history entry to reduce clutter.

### Print a wiki page

To print a wiki page, open its **More** menu and select **Print**. A printer-friendly version of the page is displayed.

### Export a wiki page

To export a wiki page, open its **More** menu, select **Export**, and then choose **Markdown**.

![Export wiki page from the More menu](openproject_user_guide_wiki_more_export.png)

Alternatively, you can use your browser's print function to save the page as a PDF.

### Delete a wiki page

To delete a wiki page, open its **More** menu and select **Delete**. Confirm the deletion in the dialog.

> [!WARNING]
> Deleted wiki pages cannot be easily restored.
