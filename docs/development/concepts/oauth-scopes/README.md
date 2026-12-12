---
sidebar_navigation:
  title: OAuth scopes
description: Get an overview of what OAuth scopes in OpenProject are for and how far they are implemented
keywords: OAuth, scopes, access tokens, authentication
---

# Development concept: OAuth scopes

The naming and meaning of OpenProject's OAuth scopes are decided in [ADR-0003: OAuth scope semantics](https://github.com/opf/openproject/blob/dev/docs/decisions/adr-0003-oauth-scope-semantics.md). This page summarizes the goal and what is implemented so far. Please follow the ADR when adding new scopes.

## Goal

The legacy scopes `api_v3`, `scim_v2`, `mcp` and `bcf_v2_1` grant access to a whole API, with all permissions of the user. New scopes restrict a token to what a client actually needs. For example, the collaboration server (Hocuspocus) receives a token that can only read and write documents.

## Key takeaways

_OpenProject's new OAuth scopes..._

- are named `op:<kind>:...`. The `op` prefix keeps them apart from the scopes of other services when an external identity provider issues tokens for several services.
- currently only exist as resource scopes, `op:resource:<resource>:<action>`, e.g. `op:resource:documents:read`
- grant access only to the endpoints that explicitly accept them. All other endpoints reject the token.
- are internal for now: OpenProject issues tokens with them itself, and they can't be assigned to OAuth applications yet.
- are checked against the format of the ADR, both when they are registered and when they are assigned to an OAuth application

## Not implemented yet

In the future, we want to make it possible that admins can assign scopes to their OAuth applications via the GUI.

Besides, the following parts of the ADR are still open:

- API scopes (`op:api:<name>`) that restrict a token to a certain API
- wildcards, e.g. `op:resource:*:read`
- location scopes that restrict access to certain workspaces
- rejecting tokens that mix legacy and new scopes
- new scopes in JWTs issued by external identity providers

## Adding a resource scope

Register the scope in your module's engine and let the endpoints that should accept it opt in. If the resource is new, add it to the list of allowed resources first, which is a deliberate change to core. The [documents engine](https://github.com/opf/openproject/blob/dev/modules/documents/lib/open_project/documents/engine.rb) and the [documents API](https://github.com/opf/openproject/blob/dev/modules/documents/lib/api/v3/documents/documents_api.rb) are an example.

## Legacy scopes

`api_v3`, `scim_v2`, `mcp` and `bcf_v2_1` predate the ADR and don't follow its format. Existing clients use them, so they stay until a major release allows a breaking change. Don't add new scopes like them.
