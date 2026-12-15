# OpenProject CKEditor build

The custom [CKEditor 5](https://github.com/ckeditor/ckeditor5) build of OpenProject: CKEditor with the CommonMark data
processor and the OpenProject plugins. See the
[WYSIWYG editor concept](../../docs/development/concepts/wysiwyg-editor/README.md) for how core uses it.

## Building

The build writes `ckeditor.js`, its source map, `ckeditor.css` and the translations to `frontend/src/vendor/ckeditor/`.
That folder is not committed.

You do not usually build by hand: the `postinstall` script of `frontend/package.json` runs `npm run setup` here, which
installs the dependencies and builds. To build again, run one of:

```shell
# In frontend/
npm run ckeditor:setup
# Or in this folder
npm run build
```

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

Run `npm run ckeditor:watch` in `frontend/`, or `npm run watch` in this folder. esbuild then rebuilds `ckeditor.js` on
every change. Reload the page to see the change.

With the Docker development setup, run the watch in the frontend container:

```shell
docker compose exec frontend npm run ckeditor:watch
```

Change the source, the tests and the core code that depends on them in the same pull request.

### Type checking

The source and tests are TypeScript, checked in strict mode. esbuild and jest strip types without checking them, so run
the checker separately:

```
npm run typecheck
```
