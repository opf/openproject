import { describe, expect, it } from 'vitest';
import { page, userEvent } from 'vitest/browser';
import { computeProjectAttributeExternalData } from '../../../../lib/components/Attribute/Project/externalHtml';
import { buildAttributeExternalDOM } from '../../../../lib/components/Attribute/Shared/externalHtml';
import { computeWorkPackageAttributeExternalData } from '../../../../lib/components/Attribute/WorkPackage/externalHtml';
import { pasteFromCKEditor, pasteHtml, type EditorDocument } from '../../../helpers/attributeHelpers';
import { renderEditor } from '../../../helpers/renderEditor';

const longTexts = [
  ['openProjectWorkPackageAttributeBlock', computeWorkPackageAttributeExternalData({ wpid: '321', attribute: 'description' }, 'block')!],
  ['openProjectProjectAttributeBlock', computeProjectAttributeExternalData({ projectId: '11', attribute: 'description' }, 'block')!],
] as const;

describe('Pasting a copied long text attribute', () => {
  it.each(longTexts)('keeps a line to type on below %s', async (type, copied) => {
    let editor!:EditorDocument;
    renderEditor({ onEditor: (created) => { editor = created; } });
    await userEvent.click(page.getByRole('textbox'));
    await userEvent.keyboard('before{Enter}');

    pasteHtml(buildAttributeExternalDOM(copied, document).outerHTML, copied.text);
    await expect.poll(() => editor.document.map((block) => block.type)).toContain(type);
    await userEvent.keyboard('after');

    await expect.poll(() => editor.document.map((block) => block.type)).toEqual(['paragraph', type, 'paragraph']);
    expect(editor.document[2].content).toMatchObject([{ text: 'after' }]);
  });
});

describe('Pasting a long text macro', () => {
  it.each([
    ['openProjectWorkPackageAttributeBlock', 'workPackageValue:321:description'],
    ['openProjectProjectAttributeBlock', 'projectValue:apollo:description'],
  ])('moves the caret from the end of the line to below %s', async (type, macro) => {
    let editor!:EditorDocument;
    renderEditor({ onEditor: (created) => { editor = created; } });
    await userEvent.click(page.getByRole('textbox'));

    pasteFromCKEditor(macro);
    await expect.poll(() => editor.document.map((block) => block.type)).toContain(type);
    await userEvent.keyboard('Next ');
    pasteFromCKEditor(macro);
    await expect.poll(() => editor.document.filter((block) => block.type === type)).toHaveLength(2);
    await userEvent.keyboard('last');

    expect(editor.document.map((block) => block.type)).toEqual([type, 'paragraph', type, 'paragraph']);
    expect(editor.document[1].content).toMatchObject([{ text: 'Next ' }]);
    expect(editor.document[3].content).toMatchObject([{ text: 'last' }]);
  });
});
