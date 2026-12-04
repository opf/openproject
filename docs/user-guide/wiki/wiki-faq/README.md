---
sidebar_navigation:
  title: Wiki FAQ
  priority: 001
description: Frequently asked questions about the OpenProject wiki.
keywords: wiki faq
---

# Frequently asked questions (FAQ) for wiki

## Is it possible to copy a wiki or a wiki page from one project into another project?

Yes. Open the wiki page, select **Export** in its **More** (three dots) menu, and choose **Markdown**. Then create a new wiki page in the other project and paste the Markdown content into the editor. Images are not included in the Markdown export and need to be added again manually.

To copy the complete wiki of a project, [duplicate the project](../../projects/project-settings/project-information/#duplicate-a-project) and select the wiki to be copied. This always creates a new project. It is not possible to copy a complete wiki into an existing project. For an existing project, copy the wiki pages one by one as described above.

## Which image formats can be used to include them on a wiki page?

You can use JPEG, PNG, GIF, BMP and WebP images on wiki pages.

## Can I include wiki pages in the left menu bar? What does "Configure menu item" mean?

Yes. Open the **More** (three dots) menu of a wiki page and select **Configure menu item**. There, you can choose whether the page is shown as a separate item in the project navigation and under which name. See [Add a wiki page to the project menu](../wiki-navigation/#add-a-wiki-page-to-the-project-menu).

## I created a wiki page but cannot find it anywhere in the menu - how can I access it?

All wiki pages of a project are shown in the sidebar of the **Wiki** module, sorted by their [page hierarchy](../create-edit-wiki/#change-the-page-hierarchy). Use the search field at the top of the sidebar to find a page by its title. To see a list of all wiki pages, you can also select **Table of contents** in the **More** menu of any wiki page.

If you want the page to be directly accessible from the project menu, [add it as a menu item](../wiki-navigation/#add-a-wiki-page-to-the-project-menu).

## I activated the wiki module in the project settings but cannot see any wiki in the project menu. What happened?

The start page of the wiki has probably been hidden from the project navigation. Open the wiki directly by adding `/wiki` to the URL of your project, for example `https://example.openproject.com/projects/your-project/wiki`. Then open the **More** menu of the start page, select **Configure menu item**, and choose **Show as menu item in project navigation**.

## What is the markup language of the wiki in OpenProject?

The wiki in OpenProject uses GitHub-flavored Markdown (GFM), with HTML for specific widgets.

## Can I use an external wiki instead of the internal wiki?

Yes. OpenProject supports integrations with external wiki providers, such as XWiki. For more information, see the **[Wiki providers](../../../system-admin-guide/wikis/wiki-providers)** documentation.
