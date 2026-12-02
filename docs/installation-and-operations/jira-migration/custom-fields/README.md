---
sidebar_navigation:
  title: Custom fields migration
description: Migration of Jira custom fields to OpenProject during a Jira Data Center migration. Supported field types, edge cases, and limitations.
keywords: Jira custom fields, OpenProject custom fields, field type mapping, field contexts, unsupported field types
---

# Custom fields migration from Jira to OpenProject

The Jira Migrator automatically detects custom fields that are actually used in your imported issues, and 
creates matching OpenProject custom fields for them. 
Fields that exist in Jira but contain no values in any imported issue are ignored.

All newly created custom fields are placed in a **Jira import** group in the form of the imported project's own 
variant of the type (see [Issue type](../field-mapping/) in the field mapping). The type's default stays unchanged, 
so the fields do not appear in other projects using the same type.

## Supported field types

The following Jira custom field types are imported:

| Jira field type              | OpenProject field type |
|------------------------------|------------------------|
| Single select                | List                   |
| Radio buttons                | List                   |
| Multi-select                 | List                   |
| Checkboxes                   | Boolean or List        |
| Text field                   | Text (short)           |
| Text area                    | Text (long)            |
| Date picker                  | Date                   |
| Date Time Picker             | Date and time          |
| Number                       | Float                  |
| URL                          | Link (URL)             |
| User picker                  | User                   |
| Multi-user picker            | User                   |
| Cascading select             | Hierarchy or List      |
| Labels                       | List                   |
| Epic Name                    | Text (short)           | 

Read more about [OpenProject custom field formats](../../../system-admin-guide/custom-fields/#custom-field-formats) and 
the [Hierarchy format](../../../system-admin-guide/custom-fields/#hierarchy-custom-field-enterprise-add-on) in particular in the system administration guide.

## Currently unsupported field types

Jira custom field types not listed above are skipped. This includes, but is not limited to, the following fields. (See [JIM-55](https://community.openproject.org/projects/JIM/work_packages/JIM-55/activity) for details):

- Version fields
- Third-party plugin fields, with the possible exception of a ScriptRunner scripted field reporting a datetime
  return type — see [Date Time Picker](#date-time-picker) below

If a field is skipped, its values are not imported and no OpenProject custom field is created for it.

The Jira Story Points field is a regular Number field and is imported as a Float custom field named "Story Points", like any Number field with values on the imported issues. Its values do not go into OpenProject's own story points, so backlogs and burndown charts show no story points. See [Agile data that is currently not migrated](../sprints-and-agile-data/#agile-data-that-is-currently-not-migrated).

## Field type details and edge cases

### Checkboxes

Jira checkbox fields (`multicheckboxes`) behave differently depending on how many options the field has in the imported data:

- **Single option**: The field becomes an OpenProject **Boolean** (yes/no) custom field named `<FieldName> - <OptionValue>`. It is `true` if the issue had that option checked.
- **Multiple options**: The field becomes a multi-value **List** custom field containing all checked values.

If a checkbox field has different option sets across projects (via Field Contexts), both rules above apply independently per context group. 
A single Jira checkbox field can result in multiple OpenProject custom fields.

### Cascading select

Jira cascading select fields have two import modes depending on your OpenProject edition:

- **Enterprise edition (custom field hierarchies are enabled)**: The field is imported as an OpenProject **Hierarchy** custom field. 
  The full parent-child tree is preserved. A selected value of `Animals > Cat` is stored as the `Cat` item under the `Animals` parent.
- **Community edition**: The field is imported as a **List** custom field. 
  The option list is flattened and each level is stored as a full path string. For example, `Animals > Cat` produces both `Animals` and `Animals / Cat` as separate list options. 
  The field is created as a multi-value list, and each issue gets every level of its selection: `Animals > Cat` sets both `Animals` and `Animals / Cat`.

### Date Time Picker

Jira's Date Time Picker custom field type is imported as an OpenProject **Date and time** custom field. The date
and the time of day carry over. Values are stored in UTC and shown in each user's time zone. Seconds are kept, but
milliseconds are dropped.

A ScriptRunner scripted field that reports a datetime return type in Jira's field metadata will also be picked up
and imported the same way, as a Date and time field. This is based only on the field's reported type, not on any
ScriptRunner-specific handling — the actual value a script produces at runtime can vary, and whether it converts
into a usable date and time has not been verified. If you use ScriptRunner fields, test this specifically with your own
data before relying on it. Scripted fields reporting any other return type are not supported.

### Labels and lists

Jira Labels fields and any String list custom fields do not expose all their allowed values within [Field contexts](#field-contexts) through the Jira API. 
Instead, the migrator scans all imported issues and collects every distinct string value actually used. 
These collected values become the option list for a single multi-value List custom field in OpenProject.

Values that do not appear in any issue are not added to the option list.

This applies only to a custom field of type Labels. Jira's standard Labels field, present by default on every
issue, is a system field rather than a custom field and is not covered by this or any other part of the custom
field migration.

### Option lists with incomplete allowed values

On Jira Data Center 9.3 and newer, the migrator reads each field's options per field context directly, so options are
reported also for a field that sits on no edit screen. 

On older Jira versions the options have to be read off an issue's edit screen, which only reports the options 
a field currently offers there. Options removed from a field context after issues were set - and fields that sit on 
no edit screen at all - therefore report no allowed values, or fewer than the imported issues actually use.

To avoid losing those values, the migrator also collects the options found on the imported issues themselves and adds 
any that the API did not report to the option list of the custom field the issue is imported into. This applies to 
single select, radio button, multi-select, checkbox and cascading select fields.

### Text areas and wiki markup

Jira text area fields store content in Jira wiki markup format. The migrator automatically converts this markup to OpenProject's Markdown format. 
The conversion covers common elements (headings, bold, italic, links, code blocks, tables), but plugin-specific markup may not convert perfectly.

### User fields

User picker and multi-user picker fields are resolved by matching the Jira user key to a user imported in the same run.
Users are only imported if they are referenced elsewhere on an imported issue (as creator, reporter, assignee, watcher, comment, attachment, worklog or history author, or via an @mention). If the Jira user was not imported, the user reference is dropped for that field value.

### Field contexts

In Jira Data Center, a single custom field can have different allowed values in different projects or for different issue types, via **Field Contexts**. 
The migrator handles this as follows:

- Each distinct set of allowed values becomes a **separate OpenProject custom field**.
- If multiple context groups are detected for one Jira field, each resulting custom field is named `<FieldName> (<ProjectKeys>)` to disambiguate, e.g. `Severity (ABC, DEF)` if a context covers several projects.
- If all contexts share the same allowed values, a single custom field is created without a project suffix.
- Context names are not available via the API.
  The migrator uses project keys as suffixes to disambiguate contexts, but the original context names are not preserved.

During issue import, each issue is matched to the context whose projects and issue types fit. 
If no context matches, the first available context is used as a fallback so no data is silently lost. 
The custom field an issue resolves to is added to that issue's type (in the "Jira import" group of the type's form), whether it was matched or used as a fallback. This also applies to existing OpenProject types that the import reuses.

### Deduplication with existing custom fields

If an OpenProject custom field with the same name and format already exists (from a previous import run or created manually), 
the migrator reuses it instead of creating a duplicate. The existing custom field is linked to the import and its values are preserved.

If a name collision exists but the formats differ, the migrator appends a numeric suffix to the new field name (e.g., `My Field (2)`).
Such a numeric suffix is disregarded when the migrator looks for a field to reuse, so a later run reuses `My Field (2)`
instead of creating `My Field (3)`. Only a numeric suffix is treated this way - the project-key suffixes described under
[Field contexts](#field-contexts) stay part of the name.

For **Hierarchy** and **List** fields, deduplication is attempted but not guaranteed because option lists may differ. 
A new custom field with a numeric suffix may be created for these types.

This is a separate mechanism from the option merging described under [Field contexts](#field-contexts) above, which only
combines identical option sets *within a single import run*. Deduplication decides whether to reuse a field that already
exists before that run starts; it does not retroactively affect how contexts were grouped during the run itself.

## Custom fields you see in OpenProject but not on the Jira issue

After a migration you may find custom fields on a work package that the corresponding Jira issue does not show at
all - often company-wide fields belonging to entirely different teams or projects.

This is expected. Jira decides *separately* whether a field holds a value and whether it is displayed:

- The issue view renders only the fields on the screen configured for that project and issue type.
- The value itself lives on the issue regardless, and Jira's REST API reports every field that has one.

The migrator imports what the API reports, because a value that exists is data worth keeping - it does not read
your screen or field configuration schemes. A field whose context covers all projects (a "global" custom field)
therefore comes across as soon as any imported issue carries a value for it, even where Jira keeps it hidden.

Such values usually arrive without anyone filling the field in on that issue:

- a **default value** on the field, applied when the issue was created
- a **workflow post function**, **automation rule** or **script** writing to the field
- a **bulk change** or CSV import that covered the field
- the issue having been **moved from another project** whose screens did show it

To check one in Jira, open *Administration → Issues → Custom fields*, find the field and inspect its contexts and
the screens it is on. If you do not want these fields in OpenProject, you have two options in
Jira before importing: clear the values or assign them only to projects where you want them to appear in OpenProject.
