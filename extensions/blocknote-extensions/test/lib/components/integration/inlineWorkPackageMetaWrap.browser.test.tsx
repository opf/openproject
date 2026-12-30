import { describe, it, expect } from 'vitest';
import { render } from 'vitest-browser-react';
import { page } from 'vitest/browser';
import { InlineWpXS, InlineWpS } from '../../../../lib/components/WorkPackage/Inline/InlineWpSizes';
import { mockWorkPackage } from '../../../mocks/handlers';

// Container narrow enough that the meta cluster (#ID TYPE [STATUS]) cannot sit on a single
// line, but wide enough for the widest single part. The ID and the status pill are
// `white-space: nowrap`, so the cluster can only stay inside the container by wrapping
// *between* parts, at the zero-width space that separates them. The S inline WP has the extra
// (wide) status pill, so it needs more room for its widest single part than the XS inline WP does.
const S_NARROW_WIDTH = '110px';
const XS_NARROW_WIDTH = '80px';

describe('InlineWpSizes - wrap between meta parts', () => {
  it('InlineWpS wraps between parts instead of overflowing a narrow container', async () => {
    render(
      <div data-testid="narrow-wrapper" style={{ width: S_NARROW_WIDTH }}>
        <InlineWpS wp={mockWorkPackage} />
      </div>
    );

    const wrapperLocator = page.getByTestId('narrow-wrapper');
    await expect.element(wrapperLocator).toBeVisible();
    // All parts remain fully visible — wrapping between them, never truncating within them.
    await expect.element(page.getByText(`#${mockWorkPackage.displayId}`)).toBeVisible();
    await expect.element(page.getByText(mockWorkPackage._links.status.title)).toBeVisible();
    await expect.element(page.getByText(mockWorkPackage.subject)).toBeVisible();

    const wrapperElement = await wrapperLocator.element();
    // scrollWidth > clientWidth means the inline WP overflows horizontally (the meta cluster could
    // not break). Wrapping between parts keeps scrollWidth === clientWidth.
    expect(wrapperElement.scrollWidth).toBeLessThanOrEqual(wrapperElement.clientWidth);
  });

  it('InlineWpXS wraps between parts instead of overflowing a narrow container', async () => {
    render(
      <div data-testid="narrow-wrapper" style={{ width: XS_NARROW_WIDTH }}>
        <InlineWpXS wp={mockWorkPackage} />
      </div>
    );

    const wrapperLocator = page.getByTestId('narrow-wrapper');
    await expect.element(wrapperLocator).toBeVisible();
    await expect.element(page.getByText(`#${mockWorkPackage.displayId}`)).toBeVisible();
    await expect.element(page.getByText(mockWorkPackage.subject)).toBeVisible();

    const wrapperElement = await wrapperLocator.element();
    expect(wrapperElement.scrollWidth).toBeLessThanOrEqual(wrapperElement.clientWidth);
  });

  const renderWithType = (typeTitle:string) => {
    const wp = {
      ...mockWorkPackage,
      _links: { ...mockWorkPackage._links, type: { ...mockWorkPackage._links.type, title: typeTitle } },
    };

    render(
      <div data-testid="narrow-wrapper" style={{ width: '320px' }}>
        <InlineWpS wp={wp} />
      </div>
    );
    return page.getByTestId('narrow-wrapper');
  };

  it('InlineWpS wraps a type that is wider than the container', async () => {
    const typeTitle = 'TYPE WITH EXCEPTIONALLY LONG NAME TO MATCH WHAT CECILE HAS ON THE QA INSTANCE';
    const wrapperLocator = renderWithType(typeTitle);

    await expect.element(wrapperLocator).toBeVisible();
    await expect.element(page.getByText(typeTitle)).toBeVisible();

    const wrapperElement = await wrapperLocator.element();
    expect(wrapperElement.scrollWidth).toBeLessThanOrEqual(wrapperElement.clientWidth);
  });

  it('InlineWpS breaks a type that is a single word wider than the container', async () => {
    const typeTitle = 'VERYVERYVERYVERYVERYVERYVERYVERYVERYVERYVERYVERYLONGTYPE';
    const wrapperLocator = renderWithType(typeTitle);

    await expect.element(wrapperLocator).toBeVisible();
    await expect.element(page.getByText(typeTitle)).toBeVisible();

    const wrapperElement = await wrapperLocator.element();
    const inlineWpPadding = 2 * 6;
    expect(wrapperElement.scrollWidth - wrapperElement.clientWidth).toBeLessThanOrEqual(inlineWpPadding);
  });
});
