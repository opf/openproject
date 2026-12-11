import { describe, it, expect, vi } from 'vitest';
import { page, userEvent } from 'vitest/browser';
import { renderEditor } from '../../../helpers/renderEditor';
import {
  computeWorkPackageBlockExternalData,
  buildWorkPackageBlockExternalDOM,
} from '../../../../lib/components/BlockWorkPackage/externalHtml';
import {
  computeWorkPackageInlineExternalData,
  buildWorkPackageInlineExternalDOM,
} from '../../../../lib/components/InlineWorkPackage/externalHtml';
import { BLOCK_WP_TYPE, INLINE_WP_TYPE } from '../../../../lib/utils/nodeTypes';

// Simulate a paste from an external source (e.g. Hocuspocus markdown export or
// another editor) by dispatching a ClipboardEvent carrying the serialized HTML.
function pasteHtml(html:string, plain:string) {
  const el = document.querySelector('[contenteditable]');
  if (!(el instanceof HTMLElement)) {
    throw new Error('Could not find a [contenteditable] element to dispatch paste on');
  }
  const dt = new DataTransfer();
  dt.setData('text/html', html);
  dt.setData('text/plain', plain);
  el.dispatchEvent(new ClipboardEvent('paste', { clipboardData: dt, bubbles: true, cancelable: true }));
}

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
  it('recreates an inline chip from serialized HTML', async () => {
    renderEditor();
    await userEvent.click(page.getByRole('textbox'));

    const data = computeWorkPackageInlineExternalData({ wpid: '123', size: 's' })!;
    pasteHtml(buildWorkPackageInlineExternalDOM(data, document).outerHTML, '#123');

    await expect.element(page.getByText('#123')).toBeVisible();
    await expect.element(page.getByText('Fix login bug')).toBeVisible();
  });
});

describe('Paste work packages copied in another browser', () => {
  it('recreates the cards and chips instead of plain links', async () => {
    let editor:any;
    renderEditor({
      onEditor: (e) => { editor = e; },
      initialContent: [
        { type: 'paragraph', content: ['See ', { type: INLINE_WP_TYPE, props: { wpid: '123' } }, ' now'] },
        { type: BLOCK_WP_TYPE, props: { wpid: 456, size: 'xl' } },
        { type: 'paragraph', content: ['Done'] },
      ],
    });
    await expect.element(page.getByTestId('block-card')).toBeVisible();

    const copied = new DataTransfer();
    const onCopy = (event:ClipboardEvent) => {
      for (const type of ['text/html', 'text/plain']) copied.setData(type, event.clipboardData!.getData(type));
    };
    window.addEventListener('copy', onCopy);
    editor.focus();
    editor.setSelection(editor.document[0], editor.document[2]);
    await userEvent.keyboard('{Control>}c{/Control}');
    window.removeEventListener('copy', onCopy);

    editor.replaceBlocks(editor.document, [{ type: 'paragraph' }]);
    await userEvent.click(page.getByRole('textbox'));
    pasteHtml(copied.getData('text/html'), copied.getData('text/plain'));

    await vi.waitFor(() => {
      expect(editor.document).toMatchObject([
        { type: 'paragraph', content: [{ type: 'text' }, { type: INLINE_WP_TYPE }, { type: 'text' }] },
        { type: BLOCK_WP_TYPE, props: { wpid: 456, size: 'xl' } },
        { type: 'paragraph', content: [{ type: 'text' }] },
      ]);
    });
  });
});
