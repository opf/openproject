# OpenProject CKEditor5 build repository

This repository acts as a separated source for the custom CKEditor5 builds referenced in OpenProject.

[https://github.com/opf/openproject](https://github.com/opf/openproject)

[https://github.com/ckeditor/ckeditor5](https://github.com/ckeditor/ckeditor5)

## Setup

### Install the dependencies

```shell
# In this repository's root (commonmark-ckeditor-build)
npm install
# Or with docker:
docker compose run --rm install
```

### Reference the link in OpenProject

```shell
export OPENPROJECT_CORE=/path/to/openproject/root
```

If using the docker compose services, the `OPENPROJECT_CORE` environment variable must be set in the `.env` file.

## Building

To build for the OpenProject core, run `npm run build` or `docker compose run --rm build`. This will override the
`frontend/src/vendor/ckeditor/*` contents in the core repository with the newest build. You need to run this
before opening a pull request.

> [!IMPORTANT]
> Please ensure that for any changes in this repository, you have a core repository pull request with the output
> of `npm run build`, so that all core tests can run and confirm your changes. Both pull requests should _always_ be
> merged at the same time, never alone.

### Updating CKEditor

Whenever a new CKEditor release is made, there are a plethora of packages to be updated. The easiest is to
use [npm-check-updates](https://www.npmjs.com/package/npm-check-updates) to update all dependencies in the package.json
and then rebuild + run openproject tests.

### Patch for ckeditor5-mention plugin

We use `patch-package` (https://www.npmjs.com/package/patch-package) to store a patch for the ckeditor5-mention plugin
to ensure multiple-hash mentions for work packages (e.g., `###2134`) work correctly.
See https://community.openproject.org/work_packages/47084 for context.

### Patch for ckeditor5-utils

`patches/@ckeditor+ckeditor5-utils+49.0.1.patch` backports the CKEditor 49.1.0 fix for
https://github.com/ckeditor/ckeditor5/issues/20251: `Rect#toAbsoluteRect()` counts the page scroll twice when `<body>`
is positioned, which pushes balloons such as the mention list below the iOS keyboard (OP-20912).
Remove the patch when updating CKEditor to 49.1.0 or later.

## Development

- Run `npm run watch`
- Alternatively, run `docker compose up -d watch`

Now esbuild is rebuilding the bundle on every change and writing it to `frontend/src/vendor/ckeditor/*` in the
core repository, overriding anything in there.

### Type checking

The source and tests are TypeScript, checked in strict mode. esbuild and jest strip types without checking them, so run
the checker separately:

```
npm run typecheck
```
