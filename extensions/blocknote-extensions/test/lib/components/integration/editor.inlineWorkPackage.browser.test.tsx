import { describe, it, expect, vi } from 'vitest';
import { page, userEvent } from 'vitest/browser';
import { renderEditor } from '../../../helpers/renderEditor';
import {
  openEditorAndType,
  SEARCH_PLACEHOLDER,
  insertInlineWorkPackageViaSlashMenu,
  insertInlineWorkPackageViaHash,
  openInlineWorkPackagePopover,
  openInlineWorkPackageSizeMenu,
} from '../../../helpers/editorHelpers';

describe('Inline WP - insert', () => {
  it('inserts S inline WP via slash menu - shows ID, type, status, subject', async () => {
    renderEditor();
    await insertInlineWorkPackageViaSlashMenu();

    await expect.element(page.getByText('#123')).toBeVisible();
    await expect.element(page.getByTestId('op-bn-work-package--type')).toBeVisible();
    await expect.element(page.getByText('In Progress')).toBeVisible();
    await expect.element(page.getByText('Fix login bug')).toBeVisible();
  });

  it('inserts XXS inline WP via # - shows only ID', async () => {
    renderEditor();
    await insertInlineWorkPackageViaHash('#');

    await expect.element(page.getByText('#123')).toBeVisible();
    await expect.element(page.getByTestId('op-bn-work-package--type')).not.toBeInTheDocument();
    await expect.element(page.getByText('In Progress')).not.toBeInTheDocument();
  });

  it('inserts XS inline WP via ## - shows ID, type, subject but no status', async () => {
    renderEditor();
    await insertInlineWorkPackageViaHash('##');

    await expect.element(page.getByText('#123')).toBeVisible();
    await expect.element(page.getByTestId('op-bn-work-package--type')).toBeVisible();
    await expect.element(page.getByText('In Progress')).not.toBeInTheDocument();
  });

  it('inserts S inline WP via ### — shows ID, type, status, subject', async () => {
    renderEditor();
    await insertInlineWorkPackageViaHash('###');

    await expect.element(page.getByText('#123')).toBeVisible();
    await expect.element(page.getByTestId('op-bn-work-package--type')).toBeVisible();
    await expect.element(page.getByText('In Progress')).toBeVisible();
  });
});

describe('Inline WP - resize', () => {
  it('S -> XXS: hides type, status, subject - shows only ID', async () => {
    renderEditor();
    await insertInlineWorkPackageViaSlashMenu();

    await openInlineWorkPackageSizeMenu();
    await userEvent.click(page.getByRole('menuitemradio', { name: 'Tiny', exact: true }));

    await expect.element(page.getByText('#123')).toBeVisible();
    await expect.element(page.getByTestId('op-bn-work-package--type')).not.toBeInTheDocument();
    await expect.element(page.getByText('In Progress')).not.toBeInTheDocument();
    await expect.element(page.getByText('Fix login bug')).not.toBeInTheDocument();
  });

  it('S -> XS: hides status - shows ID, type, subject', async () => {
    renderEditor();
    await insertInlineWorkPackageViaSlashMenu();

    await openInlineWorkPackageSizeMenu();
    await userEvent.click(page.getByRole('menuitemradio', { name: 'Compact', exact: true }));

    await expect.element(page.getByText('#123')).toBeVisible();
    await expect.element(page.getByTestId('op-bn-work-package--type')).toBeVisible();
    await expect.element(page.getByText('In Progress')).not.toBeInTheDocument();
    await expect.element(page.getByText('Fix login bug')).toBeVisible();
  });

  it('XS -> XXS: hides type, subject and status - shows only ID', async () => {
    renderEditor();
    await insertInlineWorkPackageViaHash('##');

    await openInlineWorkPackageSizeMenu();
    await userEvent.click(page.getByRole('menuitemradio', { name: 'Tiny', exact: true }));

    await expect.element(page.getByText('#123')).toBeVisible();
    await expect.element(page.getByTestId('op-bn-work-package--type')).not.toBeInTheDocument();
    await expect.element(page.getByText('In Progress')).not.toBeInTheDocument();
    await expect.element(page.getByText('Fix login bug')).not.toBeInTheDocument();
  });

  it('closes the options once a size is picked', async () => {
    renderEditor();
    await insertInlineWorkPackageViaSlashMenu();

    await openInlineWorkPackageSizeMenu();
    await userEvent.click(page.getByRole('menuitemradio', { name: 'Compact', exact: true }));

    await expect.element(page.getByText('In Progress')).not.toBeInTheDocument();
    await expect.element(page.getByTestId('popover-content')).not.toBeInTheDocument();
  });
});

describe('Inline WP - popover UX', () => {
  it('popover is not visible before clicking the inline WP', async () => {
    renderEditor();
    await insertInlineWorkPackageViaSlashMenu();

    await expect.element(page.getByTestId('popover-content')).not.toBeInTheDocument();
  });

  it('clicking the inline WP opens the popover', async () => {
    renderEditor();
    await insertInlineWorkPackageViaSlashMenu();

    await openInlineWorkPackagePopover();
    await expect.element(page.getByTestId('popover-content')).toBeVisible();
  });

  it('"Open" button opens the work package in a new tab', async () => {
    const openSpy = vi.spyOn(window, 'open').mockReturnValue(null);
    renderEditor();
    await insertInlineWorkPackageViaSlashMenu();

    await openInlineWorkPackagePopover();
    await userEvent.click(page.getByTitle('Open in new tab'));

    expect(openSpy).toHaveBeenCalledWith(
      expect.stringContaining('/wp/123'),
      '_blank',
      'noopener,noreferrer',
    );
    openSpy.mockRestore();
  });
});

describe('Inline WP - remove', () => {
  it('removing an inline WP removes it from the editor', async () => {
    renderEditor();
    await insertInlineWorkPackageViaSlashMenu();

    await openInlineWorkPackagePopover();
    await userEvent.click(page.getByTestId('remove-btn'));

    await expect.element(page.getByText('#123')).not.toBeInTheDocument();
    await expect.element(page.getByText('In Progress')).not.toBeInTheDocument();
  });
});

describe('Inline WP - selection', () => {
  it('the inline WP is not text-selectable', async () => {
    renderEditor();
    await insertInlineWorkPackageViaHash('#');

    const inlineWp = page.getByText('#123').first().element().closest('.op-bn-inline-wp')!;

    expect(getComputedStyle(inlineWp).userSelect).toBe('none');
  });
});

describe('Inline WP - cancel', () => {
  it('takes the space inserted after the pending inline WP along', async () => {
    let editor:{ document:{ content?:unknown[] }[] } | undefined;
    renderEditor({ onEditor: (instance) => { editor = instance; } });
    await openEditorAndType('Before /');
    await userEvent.click(page.getByText('Link existing work package').first());
    await expect.element(page.getByPlaceholder(SEARCH_PLACEHOLDER)).toHaveFocus();

    await userEvent.keyboard('{Escape}');

    await expect.element(page.getByPlaceholder(SEARCH_PLACEHOLDER)).not.toBeInTheDocument();
    expect(editor!.document[0].content).toEqual([{ type: 'text', text: 'Before ', styles: {} }]);
  });
});
