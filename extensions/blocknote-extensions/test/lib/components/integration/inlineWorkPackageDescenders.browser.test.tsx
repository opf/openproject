import { describe, it, expect } from 'vitest';
import { render } from 'vitest-browser-react';
import { page } from 'vitest/browser';
import '@blocknote/core/fonts/inter.css';
import { InlineWpXS, InlineWpS } from '../../../../lib/components/WorkPackage/Inline/InlineWpSizes';
import { mockWorkPackage } from '../../../mocks/handlers';

const descenderSubject = 'Buggy typography jjggyypp';

const mockWpWithDescenders = { ...mockWorkPackage, subject: descenderSubject };

const inlineWpParts = () => {
  const inlineWpBox = document.querySelector('.op-bn-inline-wp-base');
  if (!inlineWpBox) throw new Error('inline WP did not render');

  const box = inlineWpBox.getBoundingClientRect();
  const boxFontSize = parseFloat(getComputedStyle(inlineWpBox).fontSize);

  return [...inlineWpBox.children].map((part) => {
    const partBox = part.getBoundingClientRect();
    return {
      text: part.textContent,
      below: partBox.bottom - box.bottom,
      above: box.top - partBox.top,
      isLargerThanBox: parseFloat(getComputedStyle(part).fontSize) > boxFontSize,
    };
  });
};

describe('InlineWpSizes - the inline WP box contains its parts', () => {
  it.each([
    ['InlineWpS', <InlineWpS wp={mockWpWithDescenders} />],
    ['InlineWpXS', <InlineWpXS wp={mockWpWithDescenders} />],
  ])('%s keeps every part inside the painted inline WP box', async (_name, inlineWp) => {
    render(<div style={{ width: '600px', fontFamily: 'Inter' }}>{inlineWp}</div>);

    await expect.element(page.getByText(descenderSubject)).toBeVisible();
    await document.fonts.load('400 12px Inter');
    await document.fonts.load('600 14px Inter');
    expect(document.fonts.check('600 14px Inter')).toBe(true);

    const parts = inlineWpParts();
    expect(parts.length).toBeGreaterThan(1);

    for (const part of parts) {
      expect.soft(
        part.below,
        `"${part.text}" hangs ${part.below.toFixed(2)}px below the inline WP box`,
      ).toBeLessThanOrEqual(0);

      if (part.isLargerThanBox) continue;

      expect.soft(
        part.above,
        `"${part.text}" sticks ${part.above.toFixed(2)}px above the inline WP box`,
      ).toBeLessThanOrEqual(0);
    }
  });
});
