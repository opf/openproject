import { describe, it, expect, vi, beforeEach, afterEach } from 'vitest';
import { render, cleanup } from 'vitest-browser-react';
import { page, userEvent } from 'vitest/browser';
import { useState } from 'react';
import { InlineWorkPackage } from '../../../../lib/components/WorkPackage/Inline/InlineWorkPackage';
import { worker } from '../../../mocks/browser';
import { renderEditor } from '../../../helpers/renderEditor';
import { insertBlockWorkPackageViaSlashMenu } from '../../../helpers/editorHelpers';
import { loadServerErrorWorkPackages, loadUnavailableWorkPackages } from '../../../helpers/requestHelpers';

afterEach(() => {
  cleanup();
  worker.resetHandlers();
});

// Insert an inline work package whose detail fetch fails (the search list is
// mocked separately, so the search flow still succeeds).
async function insertUnavailableInlineWorkPackage() {
  const editorEl = page.getByRole('textbox');
  await expect.element(editorEl).toBeVisible();
  await userEvent.click(editorEl);
  await userEvent.type(editorEl, ' /');

  await expect.element(page.getByText('Link existing work package').first()).toBeVisible();
  await userEvent.click(page.getByText('Link existing work package').first());

  const searchInput = page.getByPlaceholder('Search by work package ID or subject');
  await expect.element(searchInput).toBeVisible();
  await userEvent.type(searchInput, 'Fix');
  await expect.element(page.getByText('Fix login bug')).toBeVisible();
  await userEvent.click(page.getByText('Fix login bug'));

  await expect.element(searchInput).not.toBeInTheDocument();
}

describe('Inline WP - unavailable work package', () => {
  it('shows eye-closed icon and "Work package unavailable: no permission" on 404', async () => {
    loadUnavailableWorkPackages(999);

    render(
      <InlineWorkPackage
        inlineContent={{ props: { wpid: '999', size: 's', displayId: '999' } }}
        contentRef={vi.fn()}
      />
    );

    await expect.element(page.getByText('Work package unavailable: no permission')).toBeVisible();
    const inlineWp = page.getByText('Work package unavailable: no permission').element().closest('.op-bn-inline-wp');
    expect(inlineWp?.querySelector('.octicon-eye-closed')).not.toBeNull();

    expect(inlineWp?.querySelector('.op-bn-work-package--id')?.textContent).toBe('#999');
    const link = inlineWp?.querySelector('a');
    expect(link?.textContent).toBe('Work package unavailable: no permission');
    expect(link?.getAttribute('href')).toBe('http://localhost:3000/wp/999');
  });

  it('shows alert icon and "Unavailable: error" on server error', async () => {
    loadServerErrorWorkPackages(999);

    render(
      <InlineWorkPackage
        inlineContent={{ props: { wpid: '999', size: 's', displayId: '999' } }}
        contentRef={vi.fn()}
      />
    );

    await expect.element(page.getByText('Unavailable: error')).toBeVisible();
    expect(
      page.getByText('Unavailable: error').element().closest('.op-bn-inline-wp')?.querySelector('.octicon-alert')
    ).not.toBeNull();
  });

  it('renders only the icon, named for assistive tech and without a native tooltip, for size xxs', async () => {
    loadUnavailableWorkPackages(999);

    render(
      <InlineWorkPackage
        inlineContent={{ props: { wpid: '999', size: 'xxs', displayId: '999' } }}
        contentRef={vi.fn()}
      />
    );

    await vi.waitFor(() => {
      expect(document.querySelector('.op-bn-inline-wp .octicon-eye-closed')).not.toBeNull();
    });
    const inlineWp = document.querySelector('.op-bn-inline-wp');
    expect(inlineWp?.textContent).toBe('');
    // The full message now lives in the preview, not a native tooltip.
    expect(inlineWp?.getAttribute('title')).toBeNull();
    const icon = page.getByRole('button', { name: 'Work package #999, Work package unavailable: no permission' });
    await expect.element(icon).toHaveAttribute('aria-haspopup', 'menu');
  });

  it('shows the unavailable card in the preview on hover for size xxs', async () => {
    loadUnavailableWorkPackages(999);

    // Off the corner: vitest 5 starts the pointer at (0,0), so hovering an inline WP
    // rendered there never fires mouseenter.
    render(
      <div style={{ padding: 20 }}>
        <InlineWorkPackage
          inlineContent={{ props: { wpid: '999', size: 'xxs', instanceId: 'test-xxs-preview' } }}
          contentRef={vi.fn()}
        />
      </div>
    );

    await vi.waitFor(() => {
      expect(document.querySelector('.op-bn-inline-wp .octicon-eye-closed')).not.toBeNull();
    });

    await userEvent.hover(page.getByRole('button', { name: /Work package unavailable/ }));

    await expect.element(page.getByTestId('wp-preview')).toBeVisible();
    await expect.element(page.getByText('Linked work package unavailable')).toBeVisible();
    await expect.element(page.getByText('You do not have permission to see this')).toBeVisible();
    // The known-format card icon is reused from the block card.
    const header = document.querySelector('.op-bn-unavailable-message--header');
    expect(header?.querySelector('.octicon-eye-closed')).not.toBeNull();

    expect(header?.querySelector('.op-bn-work-package--id')?.textContent).toBe('#999');
    const link = header?.querySelector('a');
    expect(link?.textContent).toBe('Linked work package unavailable');
    expect(link?.getAttribute('href')).toBe('http://localhost:3000/wp/999');
  });

  it('gets the selection outline on click and can be copied and pasted', async () => {
    loadUnavailableWorkPackages(123);

    renderEditor();
    await insertUnavailableInlineWorkPackage();

    await expect.element(page.getByText('Work package unavailable: no permission')).toBeVisible();
    // click the identifier, not the label — the whole label is a link
    await userEvent.click(page.getByText('#123'));

    await expect.poll(() => {
      const base = document.querySelector('.op-bn-inline-wp .op-bn-inline-wp-base');
      return base ? getComputedStyle(base).boxShadow : '';
    }).toContain('inset');

    await userEvent.keyboard('{Control>}c{/Control}');
    await userEvent.keyboard('{Control>}{End}{/Control}');
    await userEvent.keyboard('{Enter}');
    await userEvent.keyboard('{Control>}v{/Control}');

    await vi.waitFor(() => {
      expect(document.querySelectorAll('.op-bn-inline-wp').length).toBe(2);
    });
  });
  it('shows the work package once the inline WP points to one that is already loaded', async () => {
    loadUnavailableWorkPackages(999);
    const inlineWpFor = (wpid:string) => (
      <InlineWorkPackage inlineContent={{ props: { wpid, size: 's', displayId: wpid } }} contentRef={vi.fn()} />
    );

    const { rerender } = await render(inlineWpFor('123'));
    await expect.element(page.getByText('Fix login bug')).toBeVisible();

    await rerender(inlineWpFor('999'));
    await expect.element(page.getByText('Work package unavailable: no permission')).toBeVisible();

    await rerender(inlineWpFor('123'));
    await expect.element(page.getByText('Fix login bug')).toBeVisible();
  });
});

// Unauthorized inline WP whose size is held in state, so resizing re-renders
function UnavailableInlineWorkPackageWrapper({ initialSize }:{ initialSize:string }) {
  const [size, setSize] = useState(initialSize);

  return (
    <div style={{ paddingTop: '200px', paddingLeft: '20px' }}>
      <InlineWorkPackage
        inlineContent={{ props: { wpid: '999', size, displayId: '999' } }}
        contentRef={vi.fn()}
        updateInlineContent={(update) => setSize(update.props.size)}
      />
    </div>
  );
}

describe('Unavailable work package - preview indicator (touch)', () => {
  beforeEach(() => {
    vi.stubGlobal('matchMedia', (query:string) => ({
      matches: false,
      media: query,
      onchange: null,
      addEventListener: () => {},
      removeEventListener: () => {},
      addListener: () => {},
      removeListener: () => {},
      dispatchEvent: () => false,
    }));
  });

  afterEach(() => vi.unstubAllGlobals());

  it('opens the unavailable card from the indicator for size xxs', async () => {
    loadUnavailableWorkPackages(999);

    render(
      <InlineWorkPackage
        inlineContent={{ props: { wpid: '999', size: 'xxs', displayId: '999' } }}
        contentRef={vi.fn()}
      />
    );

    const indicator = page.getByTestId('wp-preview-indicator');
    await expect.element(indicator).toBeVisible();
    expect(document.querySelector('.op-bn-inline-wp')?.getAttribute('role')).toBeNull();
    const stateIcon = page.getByRole('button', { name: 'Work package #999, Work package unavailable: no permission' });
    await expect.element(stateIcon).toBeVisible();

    await userEvent.click(indicator);

    await expect.element(page.getByTestId('wp-preview')).toBeVisible();
    await expect.element(page.getByText('Linked work package unavailable')).toBeVisible();
  });
});

describe('Unavailable work package - options popover (BNE-112)', () => {
  it('inline WP: opens the popover with the Open button and resizes', async () => {
    loadUnavailableWorkPackages(999);

    render(<UnavailableInlineWorkPackageWrapper initialSize="s" />);

    await expect.element(page.getByText('Work package unavailable: no permission')).toBeVisible();
    // click the identifier, not the label — the whole label is a link
    await userEvent.click(page.getByText('#999'));

    await expect.element(page.getByTestId('popover-content')).toBeVisible();
    await expect.element(page.getByTitle('Open in new tab')).toBeVisible();

    await userEvent.click(page.getByTitle('Change size'));
    await expect.element(page.getByTestId('size-menu')).toBeVisible();
    await userEvent.click(page.getByRole('menuitemradio', { name: 'Tiny', exact: true }));

    // xxs renders icon-only, the icon named for assistive tech in place of the message
    await expect.element(page.getByRole('button', { name: 'Work package #999, Work package unavailable: no permission' }))
      .toBeVisible();
  });

  it('inline WP: removes the inline WP from the document', async () => {
    loadUnavailableWorkPackages(123);

    renderEditor();
    await insertUnavailableInlineWorkPackage();

    await expect.element(page.getByText('Work package unavailable: no permission')).toBeVisible();
    // click the identifier, not the label — the whole label is a link
    await userEvent.click(page.getByText('#123'));
    await expect.element(page.getByTestId('popover-content')).toBeVisible();

    await userEvent.click(page.getByTitle('Remove'));

    await expect.element(page.getByText('Work package unavailable: no permission')).not.toBeInTheDocument();
  });

  it('block card: opens the popover with the Open button and removes the block', async () => {
    loadUnavailableWorkPackages(123);

    renderEditor();
    await insertBlockWorkPackageViaSlashMenu();

    await expect.element(page.getByText('Linked work package unavailable')).toBeVisible();
    // click the message, not the header — the whole header is a link
    await userEvent.click(page.getByText('You do not have permission to see this'));

    await expect.element(page.getByTestId('popover-content')).toBeVisible();
    await expect.element(page.getByTitle('Open in new tab')).toBeVisible();

    await userEvent.click(page.getByTitle('Remove'));

    await expect.element(page.getByTestId('block-wp-wrapper')).not.toBeInTheDocument();
  });
});

describe('Block card - unavailable work package', () => {
  it('shows eye-closed icon and "Linked work package unavailable" on 404', async () => {
    loadUnavailableWorkPackages(123);

    renderEditor();
    await insertBlockWorkPackageViaSlashMenu();

    await expect.element(page.getByText('Linked work package unavailable')).toBeVisible();
    await expect.element(page.getByText('You do not have permission to see this')).toBeVisible();
    const header = document.querySelector('.op-bn-unavailable-message--header');
    expect(header?.querySelector('.octicon-eye-closed')).not.toBeNull();

    expect(header?.querySelector('.op-bn-work-package--id')?.textContent).toBe('#123');
    const link = header?.querySelector('a');
    expect(link?.textContent).toBe('Linked work package unavailable');
    expect(link?.getAttribute('href')).toBe('http://localhost:3000/wp/123');
  });

  it('shows alert icon and "Error" on server error', async () => {
    loadServerErrorWorkPackages(123);

    renderEditor();
    await insertBlockWorkPackageViaSlashMenu();

    await expect.element(page.getByText('Error', { exact: true })).toBeVisible();
    await expect.element(page.getByText('Could not load work package')).toBeVisible();
    expect(document.querySelector('.op-bn-unavailable-message--header .octicon-alert')).not.toBeNull();
  });
});
