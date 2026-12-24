import { describe, expect, it } from 'vitest';
import { page, userEvent } from 'vitest/browser';
import { renderEditor } from '../../../helpers/renderEditor';
import { liveRegion } from '../../../helpers/editorHelpers';
import { selectBlockNode } from '../../../../lib/utils/selection';
import { attributePropsIn, type EditorDocument } from '../../../helpers/attributeHelpers';
import type { AnyEditor } from '../../../../lib/editorTypes';

const inlineStatus = {
  type: 'openProjectProjectAttributeInline',
  props: { projectId: '11', identifier: 'apollo', attribute: 'status', display: 'value' },
};

const longText = {
  type: 'openProjectProjectAttributeBlock',
  props: { projectId: '11', identifier: 'apollo', attribute: 'description', display: 'value' },
};

const openItem = () => page.getByRole('menuitem', { name: 'Open project apollo in new tab' });

async function selectInlineAttributeWithKeyboard(key:'ArrowLeft' | 'ArrowRight'):Promise<AnyEditor> {
  let editor!:AnyEditor;
  renderEditor({
    initialContent: [{ type: 'paragraph', content: [inlineStatus] }],
    onEditor: (created) => { editor = created; },
  });
  await expect.element(page.getByRole('button', { name: 'On track' })).toBeVisible();

  editor.focus();
  editor.setTextCursorPosition(editor.document[0], key === 'ArrowLeft' ? 'end' : 'start');
  await userEvent.keyboard(`{${key}}`);
  return editor;
}

describe('Project attribute keyboard access', () => {
  it.each(['ArrowLeft', 'ArrowRight'] as const)('selects an inline attribute with %s, announces it and opens its options on Enter', async (key) => {
    await selectInlineAttributeWithKeyboard(key);

    await expect.poll(() => liveRegion()?.textContent)
      .toBe('Status of project apollo: On track. Press Enter to open its options.');

    await userEvent.keyboard('{Enter}');
    await expect.element(openItem()).toHaveFocus();
  });

  it('removes an inline attribute', async () => {
    const editor = await selectInlineAttributeWithKeyboard('ArrowLeft');
    await userEvent.keyboard('{Enter}');
    await expect.element(openItem()).toHaveFocus();

    await userEvent.keyboard('{End}');
    await expect.element(page.getByRole('menuitem', { name: 'Remove project attribute' })).toHaveFocus();
    await userEvent.keyboard('{Enter}');

    await expect.poll(() => attributePropsIn(editor as EditorDocument, inlineStatus.type)).toEqual([]);
    await expect.element(page.getByRole('textbox')).toHaveFocus();
  });

  it('announces a selected long text and opens its options on Enter', async () => {
    let editor!:AnyEditor;
    renderEditor({
      initialContent: [{ type: 'paragraph', content: 'above' }, longText],
      onEditor: (created) => { editor = created; },
    });
    await expect.element(page.getByText('To the moon')).toBeVisible();

    editor.focus();
    selectBlockNode(editor, editor.document[1].id);
    await expect.poll(() => liveRegion()?.textContent)
      .toBe('Description of project apollo. Press Enter to open its options.');

    await userEvent.keyboard('{Enter}');
    await expect.element(openItem()).toHaveFocus();
  });
});
