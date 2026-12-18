---
sidebar_navigation:
  title: Status report JSON
description: Download or send a machine-readable project status report from a work package
---

# Status report JSON

Enable **Status Reporting** in **Project settings → Modules**. Open **Status Reporting** in the project menu to view report subjects, statuses and reporting periods. The list sorts by the end of each period, newest first. Use the **Status** and **Reporter** quick filters to narrow the list.

Select **+ Status Report** and set the start date, finish date and reporter. Open the work package and select **More → Download status JSON**. The action requires work package export permission and the **Status Report** export template on the type variant. The file is downloaded as `status-report-<work package ID>.json` with media type **application/json**.

Set **Project progress (%)** under **Project settings → General → Status**. Enter a whole number from 0 to 100 or leave the field empty. The same project value appears in the PDF and JSON exports.

## Exchange between OpenProject instances

1. On the receiving instance, register a confidential [OAuth application](../../../../system-admin-guide/authentication/oauth-applications/) for the source instance. Use the callback URL shown by the source under **Administration → Integrations → Status reporting** and select the `api_v3` scope. The reporter needs an account on the receiving instance and permissions to edit the target project and create or update its work packages.
2. On the source instance, add the target connection with the receiving instance URL and the OAuth application credentials. Use the connection's **Health check** to check reachability and API compatibility. Connecting the account allows the check to verify OAuth as well. If the target is on a private network, configure the [outgoing connection allowlist](../../../../installation-and-operations/configuration/ssrf-protection/) for its address.
3. In the source project's **Project settings → General → Status reporting**, connect the target account and select **Set up target project**. OpenProject transfers the source project's configuration using the same project identifier. Set up the parent project first if needed. The target must already have the required global modules, types, forms and custom fields. The built-in **Status Report** type uses the target workflow. Setup checks the source workflow for other types.
4. Configure the **Status Report** type variant with the project attributes and embedded tables to include. Add the work packages for the report as relations.
5. Under [work package automations](../../../../system-admin-guide/manage-work-packages/work-package-automations/), create a button with the **Send status report** action and select the target connection. Use the **Status** condition to choose when the button is available. To change the status after a confirmed delivery, add the **Status** action and select a transition permitted by the workflow.

The source work package's **Activity** links to the report in the target instance and to the exact JSON sent there. With the **Status** action set to **Sent**, the report is locked after a confirmed delivery. A project administrator can move a sent report back to **Draft** by default. Configure additional roles in the work package workflow.

The receiving instance creates one report work package per project and period. Later deliveries for the same period update it and appear in its journal under the connected reporter's account. Each delivery has an automatically assigned ID. Retrying a delivery reuses that ID and the original JSON.

The receiving instance updates project status, progress and description. It creates or updates the linked work packages selected by the embedded tables and assigns their relations to the report. Source fields included in the transfer take precedence for those objects. Fields outside the transfer retain their target values.

### Set up target automations

1. In the target instance, add the statuses you want to use, such as **Received** and **Updated**, under **Administration → Work packages → Statuses**.
2. In the target **Status Report** workflow, allow the connected reporter's role to make the desired transitions. For example, allow **New → Received** on first import and **Received → Updated** on a later delivery.
3. Under **Administration → Work packages → Automations**, create a rule with the trigger **Status report received**. Set the **Type** condition to **Status Report** and add a **Project** condition to scope the rule. Add the **Status** action with **Received**.
4. Create a second rule with the trigger **Status report update received**. Use the same **Type** and **Project** conditions and add the **Status** action **Updated**. To preserve the status of reports already in review, add the **Status** condition **Received**.

The target starts a new built-in report in its local default status and preserves the local status when it applies a later delivery. The automation runs as the connected reporter on the target. A replay returns the existing report and skips the automations.

## Format 0.1

| Property | Source and meaning |
| --- | --- |
| `format`, `formatVersion` | Format identifier `openreport` and specification version `0.1`. |
| `deliveryId` | Identifier of the transferred JSON snapshot. |
| `source` | Source system name and a namespace based on the OpenProject installation UUID. |
| `project` | The project that owns the report work package. Includes its ID, identifier, name, Markdown description, status code and explanation, optional progress percentage, last update and configured project attributes. |
| `report` | The report work package ID and display identifier, title, Markdown summary, type, workflow status, period dates, configured report fields and reporter. A delivery includes an automatic sequence number in `revision` for the receiving API. |
| `sections` | Ordered embedded tables from the type variant. Each section has a configuration key, its configured name and the work packages matching the table and directly linked to the report. Items include their project identifier, last update and relationship type, direction and lag. |

IDs are strings. Use the source namespace, the object type and the ID together to identify an object. Use the display identifier and name for presentation. A work package can appear in several sections with the same ID. Map local project identifiers and custom fields to their counterparts in the receiving system.

`period.start` and `period.end` come from the report work package's start and finish dates. An unset date or progress value is represented by `null`. Work package dates use `YYYY-MM-DD`. The built-in report type and its dedicated workflow statuses include a `systemKey` for mapping across instances. The project status code, such as `at_risk`, is for machine processing.

Each custom field entry has an `id`, `name`, `fieldType` and `value`. Values can be strings, numbers, booleans, references or arrays for multi-valued fields. A reference includes an ID and a display name, plus a kind for people, groups, versions and hierarchy items. The file download omits empty custom field values. Instance-to-instance delivery includes clear values for selected fields and adds login names to user references for identity resolution. Custom fields may include a `semanticKey` for cross-instance mapping. The export follows the requesting user's permissions and includes custom columns configured for the selected embedded table.

A download from the **More** menu captures current values. Use the activity link to access the exact delivery, including the delivery ID and automatic sequence number.

## Example delivery payload

```json
{
  "format": "openreport",
  "formatVersion": "0.1",
  "deliveryId": "8444ed4c-1376-4b89-a4e4-f3a0dac665b2",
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
    "type": { "id": "5", "name": "Status Report", "systemKey": "status_report" },
    "revision": 2,
    "reporter": { "id": "4881", "name": "Lea Berger", "kind": "person", "login": "lea.berger" },
    "period": { "start": "2026-11-01", "end": "2026-11-30" },
    "workflowStatus": { "id": "2", "name": "Ready to send", "systemKey": "status_report_ready" },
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
