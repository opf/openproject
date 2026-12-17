---
sidebar_navigation:
  title: Severity assessment
  priority: 500
description: How OpenProject scores the severity of security vulnerabilities with CVSS v3.1
keywords: security, vulnerability, severity, CVSS, CVSS 3.1, scoring, responsible disclosure
---

# Severity assessment

The OpenProject security team scores every confirmed vulnerability with the [CVSS v3.1 base metrics](https://www.first.org/cvss/v3.1/specification-document). This page describes in which scenarios we assign which value to each metric, so that reporters can understand how we arrive at a score. The resulting severity determines how we handle a vulnerability, as described in the [statement on security](../statement-on-security/).

## Baseline

- We score a vulnerability against a **default installation** of the **latest stable** version of OpenProject.
- If an attack only works with a non-default configuration, the configuration lowers the score (see [Attack complexity](#attack-complexity-ac)). If it relies on a voluntarily downgraded configuration or on settings we do not recommend, we usually do not treat it as a vulnerability (see [criteria for security vulnerabilities](../statement-on-security/#criteria-for-security-vulnerabilities)).
- Roles and their permissions are not part of the default configuration. The roles that come with a new installation are only a suggestion, and organizations set up roles that fit their own needs. An attack that requires a particular combination of permissions is therefore scored as working against a default installation.
- We score what has been demonstrated. If a worse outcome would require an additional step that has not been shown to exist in OpenProject, we mention that outcome in our assessment, but it does not determine the score.
- When several vulnerabilities are chained, we score the chain only if every step works on its own against a default installation.

## Attack vector (AV)

| Value | When we use it |
|---|---|
| **Network (N)** | The vulnerability can be exploited through the web interface, the APIs, or any other endpoint OpenProject exposes over the network. This applies to almost all reports. |
| **Adjacent (A)** | The attack requires access to the same local network as the OpenProject server or the victim, for example to reach a service that is not exposed publicly. |
| **Local (L)** | The attack requires access to the server OpenProject runs on, for example a shell, the Rails console, or rake tasks. Such access usually already allows full control of the instance, so these reports are rarely vulnerabilities in OpenProject itself. |
| **Physical (P)** | The attack requires physical access to the server or the victim's device. We do not consider these reports in scope. |

## Attack complexity (AC)

| Value | When we use it |
|---|---|
| **Low (L)** | The attacker can repeat the attack reliably at will. This includes attacks that need IDs of objects, as long as these IDs are sequential, guessable, or visible to the attacker. |
| **High (H)** | Success depends on conditions outside the attacker's control. Examples are winning a race condition, knowing a value the attacker cannot obtain, such as a secret, a token, or a per-request nonce, or an instance setting that differs from the default or recommended settings. A role with a particular combination of permissions does not count as such a setting (see [Baseline](#baseline)). |

## Privileges required (PR)

| Value | When we use it |
|---|---|
| **None (N)** | The attack works without logging in, as an anonymous visitor. |
| **Low (L)** | The attacker needs an account with ordinary permissions, such as viewing or editing work packages, commenting, editing project attributes, or managing meeting agendas. This includes users who are only members of a single project. |
| **High (H)** | The attacker needs administrator privileges, or a role that grants very extensive permissions, in a project or globally. Examples are managing members or repositories of a project, and creating or managing users globally. |

## User interaction (UI)

| Value | When we use it |
|---|---|
| **None (N)** | The attack succeeds without any action by another user. |
| **Required (R)** | Another user has to take an action for the attack to succeed, for example opening a page that contains stored content, clicking a link, or navigating within the application. |

## Scope (S)

| Value | When we use it |
|---|---|
| **Unchanged (U)** | The impact stays within OpenProject's own permission model. This also applies when an attacker gains access to projects, work packages, or other data in OpenProject they should not see, because OpenProject's authorization is still the affected authority. |
| **Changed (C)** | The impact reaches a component with a different security authority. Examples are code executing in a victim's browser in the context of their session, requests to internal systems through server-side request forgery, or access to the host system or to connected services such as file storages. |

## Confidentiality (C)

| Value | When we use it |
|---|---|
| **None (N)** | No information is disclosed. |
| **Low (L)** | The attacker can learn limited information they should not have access to, with no control over what is disclosed, or only in small pieces. Examples are names, labels, or IDs of individual objects, or the fact that a user is a member of a project. |
| **High (H)** | The attacker can read large amounts of restricted data, or data that allows further access. Examples are the content of projects or work packages they are not a member of, the email addresses of all users, or credentials, API tokens, and session secrets. |

## Integrity (I)

| Value | When we use it |
|---|---|
| **None (N)** | No data can be modified. |
| **Low (L)** | The attacker can modify a limited amount of data, or create data with no further effect. Examples are creating records that have no visible impact, changing individual fields they should not be able to change, or changing the appearance of a page for other users. |
| **High (H)** | The attacker can modify any data within the affected scope, or gain further privileges. Examples are changing arbitrary work packages or projects, taking over other user accounts, or escalating their own permissions. |

## Availability (A)

| Value | When we use it |
|---|---|
| **None (N)** | The availability of OpenProject is not affected. |
| **Low (L)** | Individual features, projects, or users are disrupted, while the instance as a whole keeps working. |
| **High (H)** | The whole instance, or core functionality for all users, becomes unavailable. |

Denial of service through memory exhaustion, content size, or similar measures is generally not considered a vulnerability (see [criteria for security vulnerabilities](../statement-on-security/#criteria-for-security-vulnerabilities)).

## From score to severity

The base score maps to a severity according to the CVSS v3.1 specification. The severity determines how we process the vulnerability:

| Score | Severity | Handling |
|---|---|---|
| 0.1 – 3.9 | **Low** | Fixed in an upcoming release. Details are published with the release, a CVE is usually not requested. |
| 4.0 – 6.9 | **Medium** | Fixed in an upcoming release. Details are published with the release, a CVE is requested if needed. |
| 7.0 – 8.9 | **High** | Usually fixed within 14 calendar days in a patch release, with a pre-release notification if needed. Details are published 24 hours after the release, and a CVE is requested. |
| 9.0 – 10.0 | **Critical** | Usually fixed within 14 calendar days in a patch release, with a pre-release notification. Details are published 24 hours after the release, and a CVE is requested. |

Our score can differ from the score suggested in a report. In that case, we explain to the reporter which metrics we assessed differently and why.
