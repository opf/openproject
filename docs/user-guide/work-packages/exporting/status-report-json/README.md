---
sidebar_navigation:
  title: Status report JSON
description: Download or send a machine-readable project status report from a work package
---

# Status report JSON

Open the reporting work package and select **More → Download status JSON**. The action is available when the **Status Report** export template is enabled for the work package type variant and you can export the work package. The file is downloaded as `status-report-<work package ID>.json` with media type **application/json**.

Set **Project progress (%)** under **Project settings → General → Status**. Enter a whole number from 0 to 100 or leave the field empty. The same project value appears in the PDF and JSON exports.

## Exchange between OpenProject instances

1. On the receiving instance, register a confidential [OAuth application](../../../../system-admin-guide/authentication/oauth-applications/) for the source instance. Use the callback URL shown by the source under **Administration → Integrations → Status reporting** and select the `api_v3` scope. The reporter needs an account on the receiving instance and permissions to edit the target project and create or update its work packages.
2. On the source instance, add the target connection with the receiving instance URL and the OAuth application credentials. Use the connection's **Health check** to check reachability and API compatibility. Connecting the account allows the check to verify OAuth as well. If the target is on a private network, configure the [outgoing connection allowlist](../../../../installation-and-operations/configuration/ssrf-protection/) for its address.
3. In the source project's **Project settings → General → Status reporting**, connect the target account and select **Set up target project**. OpenProject transfers the source project's configuration using the same project identifier. Set up the parent project first if needed. The target must already have the required global modules, types, workflows, form configurations and custom fields. If a global definition is missing or incompatible, setup reports it before saving the project.
4. Enable the **Status Report** export template on the source type variant. Add a single-user custom field for the reporter and a single-value integer custom field for the revision to its form. Select those fields as the **Reporter field** and the **Report revision field** in the Status Report template settings.
5. Under [work package automations](../../../../system-admin-guide/manage-work-packages/work-package-automations/), create a button with the **Send status report** action and select the target connection. To send a report, the selected reporter sets the start and finish dates and a positive revision, then runs the automation on that report work package.

A confirmed delivery creates an activity entry on the source work package. The receiving instance creates one report work package per project and period. Later revisions update it and appear in its journal under the connected reporter's account. Repeating a confirmed revision is safe. Increase the revision before sending changed report data for the same period.

The receiving instance updates project status, progress and description. It creates or updates the linked work packages selected by the embedded tables and assigns their relations to the report. Source fields included in the transfer take precedence for those objects. Fields outside the transfer retain their target values.

## Format 0.1

| Property | Source and meaning |
| --- | --- |
| `format`, `formatVersion` | Format identifier `openreport` and specification version `0.1`. |
| `source` | Source system name and a namespace based on the OpenProject installation UUID. |
| `project` | The project that owns the report work package. Includes its ID, identifier, name, Markdown description, status code and explanation, optional progress percentage, last update and configured project attributes. |
| `report` | The report work package ID and display identifier, title, Markdown summary, type, workflow status, period dates, configured report fields, revision and reporter when set. |
| `sections` | Ordered embedded tables from the type variant. Each section has a configuration key, its configured name and the work packages matching the table and directly linked to the report. Items include their project identifier, last update and relationship type, direction and lag. |

IDs are strings. Use the source namespace, the object type and the ID together to identify an object. Use the display identifier and name for presentation. A work package can appear in several sections with the same ID. Map local project identifiers and custom fields to their counterparts in the receiving system.

`period.start` and `period.end` come from the report work package's start and finish dates. An unset date or progress value is represented by `null`. Work package dates use `YYYY-MM-DD`. Status labels are for display. The project status code, such as `at_risk`, is for machine processing.

Each custom field entry has an `id`, `name`, `fieldType` and `value`. Values can be strings, numbers, booleans, references or arrays for multi-valued fields. A reference includes an ID and a display name, plus a kind for people, groups, versions and hierarchy items. The file download omits empty custom field values. Instance-to-instance delivery includes clear values for selected fields and adds login names to user references for identity resolution. Custom fields may include a `semanticKey` for cross-instance mapping. The export follows the requesting user's permissions and includes custom columns configured for the selected embedded table.

A download captures the current values. The receiving API requires complete reporting dates, a positive revision and a reporter.

## Example delivery payload

```json
{
  "format": "openreport",
  "formatVersion": "0.1",
  "source": {
    "system": "OpenProject",
    "namespace": "urn:uuid:2ee2b816-2333-4052-85e1-ff10012ab901"
  },
  "project": {
    "id": "17",
    "identifier": "lindenhof-elektro",
    "name": "Gewerk Elektro",
    "description": "Elektroinstallation für Gebäudeteil A.",
    "status": "at_risk",
    "statusDescription": "Schutzrelais sind verspätet.",
    "updatedAt": "2026-11-30T15:00:00.000000Z",
    "progressPercent": 60,
    "attributes": [
      {
        "id": "23",
        "name": "Projektleitung",
        "fieldType": "user",
        "value": { "id": "4711", "name": "Max Mustermann", "kind": "person", "login": "max.mustermann" }
      }
    ]
  },
  "report": {
    "id": "43",
    "identifier": "ELEKTRO-43",
    "title": "Statusbericht November",
    "type": { "id": "5", "name": "Status Report" },
    "revision": 2,
    "reporter": { "id": "4881", "name": "Lea Berger", "kind": "person", "login": "lea.berger" },
    "period": { "start": "2026-11-01", "end": "2026-11-30" },
    "workflowStatus": { "id": "2", "name": "Submitted" },
    "summary": "Schutzrelais sind verspätet.",
    "attributes": []
  },
  "sections": [
    {
      "id": "query_9",
      "name": "Meilensteine",
      "items": [
        {
          "id": "44",
          "identifier": "ELEKTRO-44",
          "title": "Inbetriebnahme",
          "type": { "id": "3", "name": "Milestone" },
          "project": { "identifier": "lindenhof-elektro" },
          "updatedAt": "2026-11-30T14:00:00.000000Z",
          "workflowStatus": { "id": "1", "name": "New" },
          "startDate": null,
          "dueDate": "2026-12-21",
          "attributes": [],
          "relations": [{ "type": "relates", "direction": "outgoing", "lag": null }]
        }
      ]
    }
  ]
}
```
