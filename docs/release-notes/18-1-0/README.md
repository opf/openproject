---
title: OpenProject 18.1.0
sidebar_navigation:
    title: 18.1.0
release_version: 18.1.0
release_date: 2027-01-13
---

# OpenProject 18.1.0

Release date: 2027-01-13

We released [OpenProject 18.1.0](https://community.openproject.org/versions/9733).
The release contains several bug fixes and we recommend updating to the newest version.
In these Release Notes, we will give an overview of important feature changes. At the end, you will find a complete list of all changes and bug fixes.

## Important feature changes

OpenProject 18.1 makes it easier to find, plan and organize your work. With the new semantic search, you can find work packages by describing what you are looking for in your own words. Administrators can now decide which custom field values each project can use. The Gantt chart shows baselines and offers more flexible PDF exports. Documents keep working when you are offline. In addition, this release gives administrators more control over the AI Text Assistant, brings more of your data over from Jira and improves accessibility.

Take a look at our release video showing the most important features introduced in OpenProject 18.1:

![Release video of OpenProject 18.1](https://openproject-docs.s3.eu-central-1.amazonaws.com/videos/OpenProject_18_1_release.mp4)

### Find work packages by meaning with semantic search

OpenProject 18.1 introduces semantic search. You no longer need to know the exact words in a work package to find it. Describe what you are looking for in your own words, and OpenProject finds work packages with a similar meaning.

![Search results in OpenProject showing keyword and semantic search results together](openproject-18-1-semantic-search.png)

Semantic search works together with the keyword search you already know:

- **Global search**: The first keyword results appear as quickly as before. Semantic results are added as soon as they arrive.
- **Search page**: Hybrid search is now the default. Keyword and semantic results are shown together, and all filters and pagination still work.
- **Keyword search only**: Select **All keywords must be included** in the advanced search to see only exact matches.
- **Personal default**: Set your preferred search mode under _Account settings → Interface → Search_.

Administrators set up semantic search on its own page under _Administration → Artificial intelligence (AI) → Semantic search_. There, they can create up to five semantic indexes. The first index is activated automatically. Each index can be updated automatically, and a progress bar shows how far the indexing has come. New and edited work packages are indexed within a few minutes. If the embedding API returns errors for large requests, administrators can reduce the batch size.

To turn off semantic search, delete the active index. All searches are then based on keywords again.

Semantic search is available in the Professional plan. It requires an embedding model and the PostgreSQL extension pgvector.

### Use project-specific values for custom fields

OpenProject 18.1 lets administrators keep one global list of values for a custom field and decide which values each project can use. This works for custom fields of the formats list, hierarchy and weighted list. For example, each project can see only the cost centers that belong to it.

![Project-specific values settings in the Details tab of a custom field in OpenProject](openproject-18-1-project-specific-values-custom-fields.png)

In the **Details** tab of a custom field, administrators choose one of three options under **Project-specific values**:

- **Show the same values for all projects**: All values are available in all projects. This is the default.
- **Allow filter**: No value is available until an administrator activates it for a project.
- **Block filter**: All values are available until an administrator deactivates them for a project.

Administrators can also let project admins manage values themselves. With **Project admins can manage values at a project level**, project admins turn global values on or off for their project. With **Project admins can add project-specific values**, they add values that only their project can use. Project admins need the new permission **Manage work package custom field values** and find the values under _Project settings → Work packages → Custom fields_.

Users only see the values that are available in their project, in forms, filters and the API. If a value that is already in use is deactivated later, work packages show it as _(Value no longer available)_.

Project-specific values for custom fields are available in the Premium plan.

### See baselines in the Gantt chart

OpenProject 18.1 shows baselines directly in the Gantt chart. When you turn on a baseline, a small grey bar below each work package shows its previous dates. This makes it easy to see how your schedule has changed.

![Baseline bars showing previous dates below work packages in the OpenProject Gantt chart](openproject-18-1-gantt-baseline.png)

A dotted line connects the previous and the current dates. Hover over the grey bar to see the previous dates. Milestones show a grey diamond instead of a bar.

Baselines are available in the Basic plan. The comparison with "yesterday" remains available in the Community edition.

### Choose columns for the Gantt chart PDF export

When you export a Gantt chart to PDF, you can now choose up to six columns, for example ID, subject, start date or a custom field. This lets you share schedules that carry more information with your clients.

![Column selection in the Gantt chart PDF export dialog in OpenProject](openproject-18-1-gantt-pdf-export-columns.png)

The selected columns are saved with the view and shared with all users of that view. You can also include work packages without dates. For wide Gantt charts that span several pages, select **Repeat work package ID on every page**. This way, you can tell which bar belongs to which work package on every printed page.

The Gantt chart PDF export is available in the Basic plan.

### Keep writing in documents while offline

OpenProject 18.1 lets you keep working on a document even when your network connection drops. Your changes are saved as soon as you are back online. A hint in the header shows when you are offline and when the connection is back.

![Offline hint in the header of an OpenProject document](openproject-18-1-documents-offline.png)

Documents also get more options for technical content:

- **Syntax highlighting**: Code blocks highlight the syntax of common programming languages.
- **Math formulas**: Add math formulas and equations with KaTeX, also with slash commands.
- **More search results**: When you link a work package in a document, up to 10 results are now shown.

### More control over the AI Text Assistant

OpenProject 18.1 gives administrators more control over how the Text Assistant answers. All settings are now on one page under _Administration → Artificial intelligence (AI) → Text assistant_.

![Assistant details section of the Text Assistant settings in OpenProject administration](openproject-18-1-text-assistant-settings.png)

In the new **Assistant details** section, administrators set:

- **Model**: The language model the Text Assistant uses.
- **Thinking effort**: Off, Low, Medium or High, to balance answer quality against speed and cost.
- **Default temperature**: How predictable or varied the answers are. Each text action can also have its own temperature.

Each text action also has a new **Result** setting. With **Replace text**, the result replaces the user's text, as before. With **Copy only**, users can copy the result, but it does not replace their text. This is useful for actions like **Suggest subject**, which is set to **Copy only** on new installations.

The Text Assistant is available in the Professional plan.

### Migrate more data from Jira

OpenProject 18.1 brings more of your Jira data to OpenProject. The Jira migrator now also imports:

- Components, as categories
- Story points, rounded up to whole numbers
- Votes, in a new custom field "Votes migrated from Jira"
- Web links and remote links, as external links
- The Environment field, as a custom field
- The reporter of an issue, in a new optional **Reporter** field on work packages

Setting up a migration is also easier. **Test connection** is now the main button when you create or edit a Jira configuration. The results of the connection check are shown as a health report, and each failed check explains how to fix it. The migrator also checks your Jira version and warns you if it is not supported.

![Jira connection check shown as a health report in OpenProject](openproject-18-1-jira-connection-health-report.png)

### Move a parent work package with or without its children

When you move a work package that has children, OpenProject 18.1 now asks what should happen to them. You can move only the work package itself, or include all its descendants.

![Dialog asking whether to move child work packages along with their parent in OpenProject](openproject-18-1-move-parent-work-package-dialog.png)

- **Move just this work package**: The children stay in their current project and keep this work package as their parent.
- **Include all descendants**: The children move to the new project as well.

Only work packages that you are allowed to edit are moved. All others stay in their current project.

### Accessibility improvements

OpenProject 18.1 continues to improve accessibility:

- **Charts**: All charts on the agile reporting page now have a description that screen readers can read.
- **Empty states**: Messages for empty lists and search results are easier to understand with screen readers. Changes are announced without moving the keyboard focus.

### New Watchers tab

The Watchers tab of work packages has a new design. Use the **+ Watcher** button to add several watchers at once.

![New design of the Watchers tab of a work package in OpenProject](openproject-18-1-watchers-tab.png)

### See pipeline job statuses in the Code tab

Hover over the pipeline status of a merge request in the Code tab to see the status of each job. This helps you find out quickly why a pipeline failed. Click a job to open it.

### Administration improvements

- **Type variants**: Select several projects at once to switch their variant or remove a type from them.
- **Forms library**: Create standalone forms directly in the forms library.

## Important updates and breaking changes

### Remapping existing accounts is now an SSO provider-specific flag

The remapping setting allows an identity provider to log in a user who already has an OpenProject account, by matching the login or email that the provider sends. After the first login, that account is linked to that provider. Until now, this was a single global setting that was on by default and applied to all OpenID Connect and SAML providers at once.

With OpenProject 18.1, you set this with the **Allow remapping of existing users** option in the settings of each OpenID Connect and SAML provider:

- New providers start with the setting disabled
- When you upgrade, every existing provider receives the value of the former global setting. If you never changed that setting, remapping will be turned on for all your existing providers
- The global setting is no longer shown under _Administration → Authentication → Single Sign-On_. The `OPENPROJECT_OAUTH__ALLOW__REMAPPING__OF__EXISTING__USERS` variable is only read once during the upgrade
- Locked users and users who are already linked to the same provider are no longer remapped

> [!WARNING]
> **Remapping takes over existing accounts by design.** While the option is on, anyone who can sign in at that provider with a login or email that matches an OpenProject user is logged in as that user, including administrators. Only turning off the flag will prevent that.
>
> We recommend turning off the setting as soon as you are done migrating existing users to that provider. For all new providers, it will be off by default.

For details, see [Remapping existing users](../../system-admin-guide/authentication/login-registration-settings/#remapping-existing-users).

This was originally reported as a security advisory. Thanks to [GEONWOOHAN](https://github.com/GEONWOOHAN) for reporting this, and to [QwQP0](https://github.com/QwQP0), [minnnjuuu](https://github.com/minnnjuuu) and [love09010224](https://github.com/love09010224) for their analysis.

### New defaults for new installations

The following defaults change for new installations only. Existing installations keep their current settings.

- **Project-based work package identifiers**: Work packages use project-based identifiers by default.
- **Gravatar**: Gravatars are turned off by default to protect user privacy. You can turn them on under _Administration → Users and permissions → Avatars_.

### Internal comments are active by default in new projects

Internal comments are now active in all new projects. Administrators can change this default in a global setting.

### Text Assistant settings have moved

The model of the Text Assistant is no longer set in the LLM feature configuration. You now find it, together with the new settings, under _Administration → Artificial intelligence (AI) → Text assistant_.

### New permission for custom field values

The new project permission **Manage work package custom field values** is added automatically when you upgrade. Every role with the permission **Manage type variants** receives it. On new installations, the project admin role has it.

<!-- TODO: AUTOWORK-304 names "Manage type variants" in the acceptance criteria, but its migration uses :manage_types. Please confirm which permission is used. -->

### Renamed terms for custom fields

In custom fields of the formats list, hierarchy and weighted list, the **Items** tab is now called **Values**. The format "Weighted item list" is now called "Weighted list".


<!-- BEGIN SECURITY FIXES AUTOMATED SECTION -->

<!-- END SECURITY FIXES AUTOMATED SECTION -->
<!--more-->

<!-- BEGIN RUBY UPDATE AUTOMATED SECTION -->
<!-- END RUBY UPDATE AUTOMATED SECTION -->

## Bug fixes and changes

<!-- Warning: Anything within the below lines will be automatically removed by the release script -->
<!-- BEGIN AUTOMATED SECTION -->

- Bugfix: Fix description of tools so that LLM understand that filters can be an array of IDs \[[#75407](https://community.openproject.org/wp/75407)\]
- Bugfix: AI result pane close button differs from dialog close buttons \[[#83357](https://community.openproject.org/wp/83357)\]
- Bugfix: Remove beta notice from Admin settings AI MCP page \[[#84047](https://community.openproject.org/wp/84047)\]
- Bugfix: Changing the status of a work package in the sprint board does not update the column \[[#73663](https://community.openproject.org/wp/73663)\]
- Bugfix: &quot;Search&quot; placeholder is missing on the dropdown on sprints and backlog buckets \[[#76641](https://community.openproject.org/wp/76641)\]
- Bugfix: Several cards or rows can be selected, but only one can be dragged \[[#83738](https://community.openproject.org/wp/83738)\]
- Bugfix: Backlogs: error messages that are shown on hover on desktop web can&#39;t be shown on mobile \[[#83831](https://community.openproject.org/wp/83831)\]
- Bugfix: Backlog shows outdated lists after browser back navigation after drag and drop \[[#84042](https://community.openproject.org/wp/84042)\]
- Bugfix: AbstractController::ActionNotFound in  Bim::Bcf::IssuesController#show  \[[#84410](https://community.openproject.org/wp/84410)\]
- Bugfix: AbstractController::ActionNotFound in  Projects::IdentifierController#show \[[#84860](https://community.openproject.org/wp/84860)\]
- Bugfix: ActionController::InvalidAuthenticityToken in  ActiveStorage::DirectUploadsController#create \[[#84861](https://community.openproject.org/wp/84861)\]
- Bugfix: Workflows/Forms index: the primary button is placed incorrectly in the PageHeader \[[#84000](https://community.openproject.org/wp/84000)\]
- Bugfix: Projects Tab is shown for custom fields of types that are not customizable \[[#84400](https://community.openproject.org/wp/84400)\]
- Bugfix: Type creation wizard asks to name an existing workflow that no other variant uses \[[#84689](https://community.openproject.org/wp/84689)\]
- Bugfix: Default model flag is not processed on S3 direct upload \[[#84547](https://community.openproject.org/wp/84547)\]
- Bugfix: Moving the focus out of a work package link or attribute with an arrow key should remove the outline \[[#83861](https://community.openproject.org/wp/83861)\]
- Bugfix: Documents: text inside Preview field of the Insert work package attribute modal is not centered \[[#84322](https://community.openproject.org/wp/84322)\]
- Bugfix: Documents: spent units not showing on Work package attribute \[[#84324](https://community.openproject.org/wp/84324)\]
- Bugfix: Documents: work package type is prematurely truncated in the Insert work package attribute \[[#84331](https://community.openproject.org/wp/84331)\]
- Bugfix: Documents: newly connected users don&#39;t always see themselves as active editors \[[#69998](https://community.openproject.org/wp/69998)\]
- Bugfix: project:&lt;identifier&gt; link is not rendered for a semantic project identifier \[[#82699](https://community.openproject.org/wp/82699)\]
- Bugfix: Cross-project link prefixes ignore semantic project identifiers \[[#82700](https://community.openproject.org/wp/82700)\]
- Bugfix: Incoming email does not find the target project when the identifier case differs \[[#82701](https://community.openproject.org/wp/82701)\]
- Bugfix: Split view deep link with a semantic id does not select the table row \[[#82703](https://community.openproject.org/wp/82703)\]
- Bugfix: Creating a work package in the split screen opens a numeric URL and does not select the new row \[[#82704](https://community.openproject.org/wp/82704)\]
- Bugfix: Notification split view title differs between identifier modes \[[#82705](https://community.openproject.org/wp/82705)\]
- Bugfix: Onboarding tour opens a missing demo project on semantic instances \[[#82706](https://community.openproject.org/wp/82706)\]
- Bugfix: Global search does not mark a work package as direct hit by its semantic id \[[#82717](https://community.openproject.org/wp/82717)\]
- Bugfix: Document editor goes offline after returning with the browser&#39;s Back button \[[#84634](https://community.openproject.org/wp/84634)\]
- Bugfix: Total sum for overall costs doesn&#39;t work with hierarchy \[[#39448](https://community.openproject.org/wp/39448)\]
- Bugfix: ArgumentError in CostReportsController#index \[[#62074](https://community.openproject.org/wp/62074)\]
- Bugfix: Children ticket time entries are not reassigned when parent ticket is deleted \[[#79479](https://community.openproject.org/wp/79479)\]
- Bugfix: \[Accessibility\] Colour blind users cannot distinguish the overview graph bars \[[#64237](https://community.openproject.org/wp/64237)\]
- Bugfix: In treeView, left and right arrow keys do not move focus between parent and child nodes \[[#71068](https://community.openproject.org/wp/71068)\]
- Bugfix: Form configuration group titles are not exposed as headings \[[#71071](https://community.openproject.org/wp/71071)\]
- Bugfix: Missing padding between work package info line and action buttons \[[#73852](https://community.openproject.org/wp/73852)\]
- Bugfix: Release ActionMenu submenu focus traps when the menu is removed \[[#82991](https://community.openproject.org/wp/82991)\]
- Bugfix: Pagination wraps in narrow embedded work package tables (e.g. on My Page) \[[#83301](https://community.openproject.org/wp/83301)\]
- Bugfix: Embedded work package tables: sort direction can only be changed through the column menu \[[#83379](https://community.openproject.org/wp/83379)\]
- Bugfix: Embedded work package tables: hierarchy view can only be toggled through the column menu \[[#83380](https://community.openproject.org/wp/83380)\]
- Bugfix: Dialogs do not return keyboard focus to the control that opened them \[[#83406](https://community.openproject.org/wp/83406)\]
- Bugfix: Screen-reader cell navigation visits empty cells in Sum and Total sum rows \[[#83651](https://community.openproject.org/wp/83651)\]
- Bugfix: Saving in the main table interrupts editing in an embedded table \[[#83712](https://community.openproject.org/wp/83712)\]
- Bugfix: Close button on toast notifications is too small and labeled differently from banners \[[#83743](https://community.openproject.org/wp/83743)\]
- Bugfix: Too much space above the description in work package views \[[#83747](https://community.openproject.org/wp/83747)\]
- Bugfix: Dragged items have extra padding (boards, dashboards, my page) \[[#83736](https://community.openproject.org/wp/83736)\]
- Bugfix: On dark theme the text in the form inputs on edit link (for CKeditor links) is black and not readable \[[#83906](https://community.openproject.org/wp/83906)\]
- Bugfix: Error message for async tree views is not translated/changeable \[[#83998](https://community.openproject.org/wp/83998)\]
- Bugfix: Page Down/Up navigates too far \[[#84030](https://community.openproject.org/wp/84030)\]
- Bugfix: Tooltips are either not showing or in the wrong font \[[#84325](https://community.openproject.org/wp/84325)\]
- Bugfix: Do not show &quot;move to sections&quot; entries on the first-level menu \[[#84341](https://community.openproject.org/wp/84341)\]
- Bugfix: Sorting a hierarchy custom field is not clear in the UX \[[#84343](https://community.openproject.org/wp/84343)\]
- Bugfix: Lookbook previews broken \[[#84398](https://community.openproject.org/wp/84398)\]
- Bugfix: Safari: Shift+Space scrolls the work package table when focus is on a non-selectable row \[[#84409](https://community.openproject.org/wp/84409)\]
- Bugfix: Safari: shift + space scrolls the page \[[#84434](https://community.openproject.org/wp/84434)\]
- Bugfix: Pressing Escape closes both the Assignee dropdown and its inline editor \[[#84435](https://community.openproject.org/wp/84435)\]
- Bugfix: Aria-rowcount stays as -1 regardless of expansion state \[[#84468](https://community.openproject.org/wp/84468)\]
- Bugfix: Confusing screenreader announcement of row state \[[#84485](https://community.openproject.org/wp/84485)\]
- Bugfix: Can&#39;t deal with duplicate commits in different projects \[[#82765](https://community.openproject.org/wp/82765)\]
- Bugfix: Jira User with space in email address cannot be imported \[[#78843](https://community.openproject.org/wp/78843)\]
- Bugfix: Breadcrumb is not updated when opening Jira instance configuration page \[[#79408](https://community.openproject.org/wp/79408)\]
- Bugfix: Jira import errors are not legible in dark mode \[[#79584](https://community.openproject.org/wp/79584)\]
- Bugfix: Wrong advice from Jira migrator in case of project identifier conflict \[[#81729](https://community.openproject.org/wp/81729)\]
- Bugfix: Jira configuration form is fully reset when PAT is removed \[[#82259](https://community.openproject.org/wp/82259)\]
- Bugfix: Improve the error indicator when a sub-job fails \[[#83065](https://community.openproject.org/wp/83065)\]
- Bugfix: Status count shows 0/x even though status bar is at 100% \[[#83086](https://community.openproject.org/wp/83086)\]
- Bugfix: Importer status overview toggles \[[#83087](https://community.openproject.org/wp/83087)\]
- Bugfix: Error message is inaccurate when user tests connection with a non-admin PAT \[[#83660](https://community.openproject.org/wp/83660)\]
- Bugfix: Error message is inaccurate when user fetches data with a non-admin PAT \[[#83668](https://community.openproject.org/wp/83668)\]
- Bugfix: &#39;Reverted&#39; label is not blue on Jira import index page \[[#83676](https://community.openproject.org/wp/83676)\]
- Bugfix: Test Connection result is misleading \[[#84577](https://community.openproject.org/wp/84577)\]
- Bugfix: Not possible to filter by Reporter or to show Reporter column in work package overview \[[#84579](https://community.openproject.org/wp/84579)\]
- Bugfix: History authors are lost \[[#84638](https://community.openproject.org/wp/84638)\]
- Bugfix: Incorrect entry in migrated issue&#39;s activity \[[#84651](https://community.openproject.org/wp/84651)\]
- Bugfix: Jira migration fails for boards \[[#84890](https://community.openproject.org/wp/84890)\]
- Bugfix: ActionController::UrlGenerationError in MeetingsController#show \[[#71917](https://community.openproject.org/wp/71917)\]
- Bugfix: Unnecessary use of danger/warning semantics in &#39;Move items to next meeting&#39; dialog \[[#75906](https://community.openproject.org/wp/75906)\]
- Bugfix: When a meeting section is deleted, agenda items appear as if someone else deleted them \[[#80524](https://community.openproject.org/wp/80524)\]
- Bugfix: ActiveRecord::RecordNotUnique on MeetingOutcomesController#create \[[#80940](https://community.openproject.org/wp/80940)\]
- Bugfix: &quot;Move to next meeting&quot; is broken for seeded dev env meetings \[[#81146](https://community.openproject.org/wp/81146)\]
- Bugfix: Future meetings in a series are always shown as Planned \[[#83058](https://community.openproject.org/wp/83058)\]
- Bugfix: Work package label and attribute not aligned \[[#34799](https://community.openproject.org/wp/34799)\]
- Bugfix: Tables have good column headers, but not row headers \[[#48510](https://community.openproject.org/wp/48510)\]
- Bugfix: Improve landmark regions for the left hand navigation and right hand details panel \[[#48512](https://community.openproject.org/wp/48512)\]
- Bugfix: NoMethodError in POST::API::V3::TimeEntries::TimeEntriesAPI#/time\_entries/  \[[#62252](https://community.openproject.org/wp/62252)\]
- Bugfix: Keyboard navigation in Treeview partially broken \[[#68235](https://community.openproject.org/wp/68235)\]
- Bugfix: Marking work package via # notation is slow on large instances \[[#68920](https://community.openproject.org/wp/68920)\]
- Bugfix: Numerous accessibility issues with generic/legacy tables \[[#70214](https://community.openproject.org/wp/70214)\]
- Bugfix: Only text in generic/legacy table sort headers is clickable \[[#70215](https://community.openproject.org/wp/70215)\]
- Bugfix: Header bar: Notification badge isn&#39;t part of the clickable button area \[[#76066](https://community.openproject.org/wp/76066)\]
- Bugfix: Long WP type name breaks layout in several cases \[[#76673](https://community.openproject.org/wp/76673)\]
- Bugfix: OPENPROJECT\_AUTOLOGIN env var can&#39;t be set to disabled \[[#77271](https://community.openproject.org/wp/77271)\]
- Bugfix: Wiki - Table of Contents - Numbering deleting first numbers in TOC when the beginnen of headings match \[[#79869](https://community.openproject.org/wp/79869)\]
- Bugfix: PDF export fails with S3/Fog attachment storage \[[#80134](https://community.openproject.org/wp/80134)\]
- Bugfix: Wiki TOC macro does not jump to headings containing Chinese characters \[[#80568](https://community.openproject.org/wp/80568)\]
- Bugfix: Logos of OP predefined themes should only be used in light standard theme \[[#80710](https://community.openproject.org/wp/80710)\]
- Bugfix: SSRF protection errors not understandable to users \[[#81342](https://community.openproject.org/wp/81342)\]
- Bugfix: Make project-phase timeline labels readable \[[#81514](https://community.openproject.org/wp/81514)\]
- Bugfix: Give action columns meaningful table headers \[[#81519](https://community.openproject.org/wp/81519)\]
- Bugfix: Correct section heading hierarchy across audited pages \[[#81520](https://community.openproject.org/wp/81520)\]
- Bugfix: Give repeated landmarks distinct accessible names \[[#81521](https://community.openproject.org/wp/81521)\]
- Bugfix: wrong button for +work package in Forum on small screens \[[#81959](https://community.openproject.org/wp/81959)\]
- Bugfix: Embedded work package tables apply saved configuration only after a hard refresh \[[#82869](https://community.openproject.org/wp/82869)\]
- Bugfix: Manual sort moves can jump past unpositioned work packages on earlier pages \[[#82999](https://community.openproject.org/wp/82999)\]
- Bugfix: Work package table: blankslate stays visible while the inline create row is open \[[#83390](https://community.openproject.org/wp/83390)\]
- Bugfix: &quot;Configure view&quot; icon in the work package table header does not use Octicons \[[#83393](https://community.openproject.org/wp/83393)\]
- Bugfix: ActionView::Template::Error in  ForumsController#show \[[#83789](https://community.openproject.org/wp/83789)\]
- Bugfix: Weighted item list column on project list gives &quot;not found&quot; when empty \[[#83965](https://community.openproject.org/wp/83965)\]
- Bugfix: Gantt chart loading is very slow \[[#84020](https://community.openproject.org/wp/84020)\]
- Bugfix: TypeError in  Wikis::PagesController#browse \[[#84021](https://community.openproject.org/wp/84021)\]
- Bugfix: Members page collapsed weirdly when on smaller screen sizes \[[#84074](https://community.openproject.org/wp/84074)\]
- Bugfix: BIM S3 Direct Upload RustFS (and others) incompatibility due to extrenious form fields \[[#84091](https://community.openproject.org/wp/84091)\]
- Bugfix: BIM IFC file uploads remain pending on virus scan failure \[[#84093](https://community.openproject.org/wp/84093)\]
- Bugfix: Password managers offer to fill name fields in dialogs (Save as view, …) \[[#84284](https://community.openproject.org/wp/84284)\]
- Bugfix: TypeError in Header::ProjectsController#children \[[#84335](https://community.openproject.org/wp/84335)\]
- Bugfix: Rack::Timeout::RequestTimeoutException in WorkPackages::ReportsController#report \[[#84428](https://community.openproject.org/wp/84428)\]
- Bugfix: Reopened table editor still conflicts after its work package was saved elsewhere \[[#84525](https://community.openproject.org/wp/84525)\]
- Bugfix: Baseline tooltip is missing the summary how many days there are in between \[[#84627](https://community.openproject.org/wp/84627)\]
- Bugfix: Baseline connector looks a bit misaligned \[[#84629](https://community.openproject.org/wp/84629)\]
- Bugfix: Adding a work package to resource planner leads to error 400 \[[#83845](https://community.openproject.org/wp/83845)\]
- Bugfix: Llm::Errors::ApiError in  Llm::EmbedWorkPackagesJob#perform  \[[#83856](https://community.openproject.org/wp/83856)\]
- Bugfix: Calculated value project attribute values are not calculated for fields with «For all projects» mark \[[#80857](https://community.openproject.org/wp/80857)\]
- Bugfix: Error when expanding wiki page in a hierarchy \[[#81431](https://community.openproject.org/wp/81431)\]
- Feature: Set temperature for text actions in Admin Settings \[[#84300](https://community.openproject.org/wp/84300)\]
- Feature: Global thinking setting for AI text actions \[[#84301](https://community.openproject.org/wp/84301)\]
- Feature: Reorganizing of Text assistant admin settings \[[#84356](https://community.openproject.org/wp/84356)\]
- Feature: MCP: filter work package search by created, updated, start and finish date \[[#84526](https://community.openproject.org/wp/84526)\]
- Feature: Let admins set text actions to &quot;Copy only&quot; instead of &quot;Replace&quot; \[[#84670](https://community.openproject.org/wp/84670)\]
- Feature: Screenreader compatible description of charts \[[#81787](https://community.openproject.org/wp/81787)\]
- Feature: Multi-select UX improvements: reveal moved item \[[#83001](https://community.openproject.org/wp/83001)\]
- Feature: Automatically enable boards module on enabling backlogs \[[#83181](https://community.openproject.org/wp/83181)\]
- Feature: Handle the default status within a workflow \[[#78086](https://community.openproject.org/wp/78086)\]
- Feature: Global Administration for contextualization of list/hierarchy custom fields \[[#80361](https://community.openproject.org/wp/80361)\]
- Feature: Add permission to allow project administrators to contextualize custom fields \[[#80364](https://community.openproject.org/wp/80364)\]
- Feature: Multi-select and bulk actions on project list  \[[#80916](https://community.openproject.org/wp/80916)\]
- Feature: Rename &quot;Items&quot; tab to &quot;Values&quot; for consistent semantics \[[#83074](https://community.openproject.org/wp/83074)\]
- Feature: Allow creating standalone forms on the forms library \[[#83192](https://community.openproject.org/wp/83192)\]
- Feature: Project Administration for contextualization of list/hierarchy custom fields \[[#83648](https://community.openproject.org/wp/83648)\]
- Feature: Show more search results for the work packages search in BNE / documents \[[#79706](https://community.openproject.org/wp/79706)\]
- Feature: Continue working on documents while offline \[[#72373](https://community.openproject.org/wp/72373)\]
- Feature: Enable math formula support in BlockNote on documents \[[#81059](https://community.openproject.org/wp/81059)\]
- Feature: Enable code block syntax highlighting in BlockNote on documents \[[#81060](https://community.openproject.org/wp/81060)\]
- Feature: Use semantic identifiers by default \[[#81986](https://community.openproject.org/wp/81986)\]
- Feature: Show the unread notification count on the installed application&#39;s icon \[[#81303](https://community.openproject.org/wp/81303)\]
- Feature: Primerize Budgets forms \[[#68581](https://community.openproject.org/wp/68581)\]
- Feature: Improve accessibility of shared no-result components \[[#71073](https://community.openproject.org/wp/71073)\]
- Feature: Add validation API to Primer ColorField element \[[#81503](https://community.openproject.org/wp/81503)\]
- Feature: Possibility to decide whether to move children allong with a work package \[[#83666](https://community.openproject.org/wp/83666)\]
- Feature: Primerize Watchers tab \[[#83898](https://community.openproject.org/wp/83898)\]
- Feature: Collapse empty sections by default \[[#84062](https://community.openproject.org/wp/84062)\]
- Feature: Allow to see job statuses in code tab \[[#84101](https://community.openproject.org/wp/84101)\]
- Feature: Helpdesk Settings in Administration \[[#63585](https://community.openproject.org/wp/63585)\]
- Feature: Project admin helpdesk settings \[[#81595](https://community.openproject.org/wp/81595)\]
- Feature: Inbound email processing \[[#81596](https://community.openproject.org/wp/81596)\]
- Feature: Migrate components as categories \[[#75605](https://community.openproject.org/wp/75605)\]
- Feature: Add a Jira version check \[[#78977](https://community.openproject.org/wp/78977)\]
- Feature: Jira importer imports web links / remote links \[[#79505](https://community.openproject.org/wp/79505)\]
- Feature: Migrate votes \[[#79507](https://community.openproject.org/wp/79507)\]
- Feature: Force testing Jira configuration before saving \[[#80958](https://community.openproject.org/wp/80958)\]
- Feature: Uncheck &quot;Working days only&quot; for imported work packages \[[#81430](https://community.openproject.org/wp/81430)\]
- Feature: Migrate Environment field \[[#81607](https://community.openproject.org/wp/81607)\]
- Feature: Migrate Reporter \[[#82306](https://community.openproject.org/wp/82306)\]
- Feature: Migrate Epic Link and Epic Name fields \[[#82471](https://community.openproject.org/wp/82471)\]
- Feature: Move migrator&#39;s connection checks to health reports \[[#83119](https://community.openproject.org/wp/83119)\]
- Feature: Migrate story points \[[#83335](https://community.openproject.org/wp/83335)\]
- Feature: Add optional reporter field to work packages \[[#83609](https://community.openproject.org/wp/83609)\]
- Feature: Remove project summary page/link from work package default filters. \[[#81290](https://community.openproject.org/wp/81290)\]
- Feature: Enforce max length of of &#39;Text&#39; fields and rename them to &#39;Short text&#39; \[[#83069](https://community.openproject.org/wp/83069)\]
- Feature: Show the baseline in the Gantt chart \[[#83464](https://community.openproject.org/wp/83464)\]
- Feature: Disable gravatar profile picture by default on new installations \[[#81264](https://community.openproject.org/wp/81264)\]
- Feature:  Activate internal comments by default for all new projects \[[#83503](https://community.openproject.org/wp/83503)\]
- Feature: Make it more explorable why I can not select a work package \[[#83051](https://community.openproject.org/wp/83051)\]
- Feature: Support sub-projects in project-scoped resource planners \[[#84104](https://community.openproject.org/wp/84104)\]
- Feature: Update the semantic index when work packages are created or edited or deleted \[[#81253](https://community.openproject.org/wp/81253)\]
- Feature: Semantic search admin settings \[[#81267](https://community.openproject.org/wp/81267)\]
- Feature: Incorporate semantic search UI into the global search \[[#81268](https://community.openproject.org/wp/81268)\]
- Feature: Create semantic index with embeddings for work packages \[[#81421](https://community.openproject.org/wp/81421)\]
- Feature: Allow admins to use multiple inference providers at the same time \[[#81606](https://community.openproject.org/wp/81606)\]
- Feature: Change batch size for embedding API calls \[[#81800](https://community.openproject.org/wp/81800)\]
- Feature: Allow deleting the active semantic index \[[#83641](https://community.openproject.org/wp/83641)\]
- Feature: Show unified search results from text based and semantic search \[[#83671](https://community.openproject.org/wp/83671)\]
- Feature: Configure similarity threshold for semantic search \[[#83729](https://community.openproject.org/wp/83729)\]
- Feature: Enable or disable automatic index updates \[[#83851](https://community.openproject.org/wp/83851)\]
- Feature: Activate first created semantic index by default \[[#84076](https://community.openproject.org/wp/84076)\]
- Feature: Improve robustness of semantic search \[[#84426](https://community.openproject.org/wp/84426)\]
- Feature: Show enterprise banner on semantic search admin page \[[#84713](https://community.openproject.org/wp/84713)\]
- Feature: Project-specific values for custom fields (Contextualization of custom fields) \[[#53806](https://community.openproject.org/wp/53806)\]
- Feature: Create work packages by sending emails to helpdesk address \[[#60505](https://community.openproject.org/wp/60505)\]
- Feature: Semantic search for work packages \[[#69620](https://community.openproject.org/wp/69620)\]

<!-- END AUTOMATED SECTION -->
<!-- Warning: Anything above this line will be automatically removed by the release script -->

## Contributions
A very special thank you goes to our sponsors for this release.
Also a big thanks to our Community members for reporting bugs and helping us identify and provide fixes.
Special thanks for reporting and finding bugs go to James Neale, Darren Cadwallader, Christophe GESCHÉ, Max Mulatz, Florian Stoppacher, Markus K. Doe, Christoph Jansen, Florian Wohlschlager, Henryk Chen, Alfonso Mancilla, Joel Koch.

Last but not least, we are very grateful for our very engaged translation contributors on Crowdin, who translated quite a few OpenProject strings!
Would you like to help out with translations yourself?
Then take a look at our translation guide and find out exactly how you can contribute.
It is very much appreciated!

