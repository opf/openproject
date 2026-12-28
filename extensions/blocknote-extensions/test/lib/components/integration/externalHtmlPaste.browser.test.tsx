import { describe, it, expect } from 'vitest';
import { page, userEvent } from 'vitest/browser';
import { pasteHtml } from '../../../helpers/attributeHelpers';
import { renderEditor } from '../../../helpers/renderEditor';
import {
  computeWorkPackageBlockExternalData,
  buildWorkPackageBlockExternalDOM,
} from '../../../../lib/components/WorkPackage/Block/externalHtml';
import {
  computeWorkPackageInlineExternalData,
  buildWorkPackageInlineExternalDOM,
} from '../../../../lib/components/WorkPackage/Inline/externalHtml';

describe('Paste external HTML — block work package', () => {
  it('recreates a block card from serialized HTML', async () => {
    renderEditor();
    await userEvent.click(page.getByRole('textbox'));

    const data = computeWorkPackageBlockExternalData({ wpid: 123, size: 'm' })!;
    pasteHtml(buildWorkPackageBlockExternalDOM(data, document).outerHTML, '#123');

    await expect.element(page.getByTestId('block-card')).toBeVisible();
    await expect.element(page.getByText('Fix login bug')).toBeVisible();
  });
});

describe('Paste external HTML — inline work package', () => {
  it('recreates an inline WP from serialized HTML', async () => {
    renderEditor();
    await userEvent.click(page.getByRole('textbox'));

    const data = computeWorkPackageInlineExternalData({ wpid: '123', size: 's' })!;
    pasteHtml(buildWorkPackageInlineExternalDOM(data, document).outerHTML, '#123');

    await expect.element(page.getByText('#123')).toBeVisible();
    await expect.element(page.getByText('Fix login bug')).toBeVisible();
  });
});
