import { describe, it, expect } from 'vitest';
import { render } from 'vitest-browser-react';
import { page } from 'vitest/browser';
import { InlineWpXS, InlineWpS } from '../../../../lib/components/WorkPackage/Inline/InlineWpSizes';
import { mockWorkPackage } from '../../../mocks/handlers';

const longSubject = 'This is a very long work package subject that must always be shown in full without any truncation';

const mockWpWithLongSubject = {
  ...mockWorkPackage,
  subject: longSubject,
};

describe('InlineWpSizes - long subject', () => {
  it('InlineWpXS shows the full subject and wraps instead of overflowing a narrow container', async () => {
    render(
      <div data-testid="narrow-wrapper" style={{ width: '300px' }}>
        <InlineWpXS wp={mockWpWithLongSubject} />
      </div>
    );

    const wrapperLocator = page.getByTestId('narrow-wrapper');
    await expect.element(wrapperLocator).toBeVisible();
    await expect.element(page.getByText(longSubject)).toBeVisible();

    const wrapperElement = await wrapperLocator.element();
    // scrollWidth > clientWidth means content overflows horizontally (inline WP extends past the
    // right edge of the editor). Wrapping keeps scrollWidth === clientWidth.
    expect(wrapperElement.scrollWidth).toBeLessThanOrEqual(wrapperElement.clientWidth);
  });

  it('InlineWpS shows the full subject and wraps instead of overflowing a narrow container', async () => {
    render(
      <div data-testid="narrow-wrapper" style={{ width: '300px' }}>
        <InlineWpS wp={mockWpWithLongSubject} />
      </div>
    );

    const wrapperLocator = page.getByTestId('narrow-wrapper');
    await expect.element(wrapperLocator).toBeVisible();
    await expect.element(page.getByText(longSubject)).toBeVisible();

    const wrapperElement = await wrapperLocator.element();
    // scrollWidth > clientWidth means content overflows horizontally (inline WP extends past the
    // right edge of the editor). Wrapping keeps scrollWidth === clientWidth.
    expect(wrapperElement.scrollWidth).toBeLessThanOrEqual(wrapperElement.clientWidth);
  });
});
