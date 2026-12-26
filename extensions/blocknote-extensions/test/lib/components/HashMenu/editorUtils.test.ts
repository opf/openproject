// @vitest-environment jsdom
import { describe, it, expect } from 'vitest';
import {
  createWpForTarget,
  insertInlineWp,
  insertWpForTarget,
  removeTriggerBeforeInlineWp,
} from '../../../../lib/components/HashMenu/editorUtils';
import { pendingWorkPackages } from '../../../../lib/components/WorkPackage/Inline/pending';
import { INLINE_WP_TYPE, BLOCK_WP_TYPE } from '../../../../lib/utils/nodeTypes';
import type { WorkPackage } from '../../../../lib/openProjectTypes';
import {
  blockContent,
  blockText,
  blockTypes,
  inlineWpContent,
  createHeadlessEditor,
  createHeadlessEditorWithText,
  nthInlineWpPosition,
  placeCursorAfterText,
  textContent,
} from '../../../helpers/headlessEditor';

const workPackage = { id: 1, displayId: '1', subject: 'Fix bug' } as unknown as WorkPackage;

describe('removeTriggerBeforeInlineWp', () => {
  it('removes a single leftover # before the inline WP', () => {
    const editor = createHeadlessEditor([textContent('Hello #'), inlineWpContent('1', 'xxs')]);

    removeTriggerBeforeInlineWp(editor, nthInlineWpPosition(editor));

    expect(blockText(editor)).toBe('Hello ');
  });

  it('removes multiple leftover hashes (##, ###) before the inline WP', () => {
    const editor = createHeadlessEditor([textContent('Hello ###'), inlineWpContent('1')]);

    removeTriggerBeforeInlineWp(editor, nthInlineWpPosition(editor));

    expect(blockText(editor)).toBe('Hello ');
  });

  it('returns the position the inline WP moved to', () => {
    const editor = createHeadlessEditor([textContent('Hello ###'), inlineWpContent('1')]);
    const positionBefore = nthInlineWpPosition(editor);

    const positionAfter = removeTriggerBeforeInlineWp(editor, positionBefore);

    expect(positionAfter).toBe(positionBefore - 3);
    expect(positionAfter).toBe(nthInlineWpPosition(editor));
  });

  it('leaves an earlier # in the line alone — removes only the trailing hashes', () => {
    const editor = createHeadlessEditor([
      textContent('Pre #one #two #'),
      inlineWpContent('1', 'xxs'),
    ]);

    removeTriggerBeforeInlineWp(editor, nthInlineWpPosition(editor));

    expect(blockText(editor)).toBe('Pre #one #two ');
  });

  it('preserves a preceding #word — does not over-delete an existing hash like "#42"', () => {
    const editor = createHeadlessEditor([textContent('See PR #42'), inlineWpContent('1', 'xxs')]);

    removeTriggerBeforeInlineWp(editor, nthInlineWpPosition(editor));

    expect(blockText(editor)).toBe('See PR #42');
  });

  it('removes the previous text node entirely when only # remains', () => {
    const editor = createHeadlessEditor([textContent('#'), inlineWpContent('1', 'xxs')]);

    removeTriggerBeforeInlineWp(editor, nthInlineWpPosition(editor));

    expect(blockContent(editor)[0].type).toBe(INLINE_WP_TYPE);
  });

  it('does nothing if the given position is not an inline WP', () => {
    const editor = createHeadlessEditorWithText('Hello #foo');
    const before = JSON.stringify(editor.document);

    expect(removeTriggerBeforeInlineWp(editor, 0)).toBe(0);
    expect(JSON.stringify(editor.document)).toBe(before);
  });

  it('does nothing when there is no preceding text node', () => {
    const editor = createHeadlessEditor([inlineWpContent('1', 'xxs')]);
    const before = JSON.stringify(editor.document);

    removeTriggerBeforeInlineWp(editor, nthInlineWpPosition(editor));

    expect(JSON.stringify(editor.document)).toBe(before);
  });
});

describe('insertInlineWp', () => {
  it('inserts an inline WP with the work package ID and size, followed by a space', () => {
    const editor = createHeadlessEditorWithText('test ');

    insertInlineWp(editor, workPackage, 'xxs');

    expect(blockContent(editor)).toMatchObject([
      { type: 'text', text: 'test ' },
      { type: INLINE_WP_TYPE, props: { wpid: '1', size: 'xxs' } },
      { type: 'text', text: ' ' },
    ]);
  });
});

describe('insertWpForTarget', () => {
  it('inserts an inline WP of the target size, replacing the trigger hashes', () => {
    const editor = createHeadlessEditorWithText('##');

    insertWpForTarget(editor, workPackage, { kind: 'inline', size: 'xs' });

    expect(blockTypes(editor)).toEqual(['paragraph']);
    expect(blockContent(editor)).toMatchObject([
      { type: INLINE_WP_TYPE, props: { wpid: '1', size: 'xs' } },
      { type: 'text', text: ' ' },
    ]);
  });

  it('inserts a block card, replacing the trigger hashes and leaving no inline WP', () => {
    const editor = createHeadlessEditorWithText('###');

    insertWpForTarget(editor, workPackage, { kind: 'block', size: 'm' });

    expect(blockTypes(editor)).toEqual([BLOCK_WP_TYPE, 'paragraph']);
    expect(editor.document[0].props).toMatchObject({ wpid: 1, size: 'm', displayId: '1' });
    expect(nthInlineWpPosition(editor)).toBe(-1);
  });

  it('moves text that follows the trigger below the card', () => {
    const editor = createHeadlessEditor('### World');
    placeCursorAfterText(editor, '###');

    insertWpForTarget(editor, workPackage, { kind: 'block', size: 'm' });

    expect(blockTypes(editor)).toEqual([BLOCK_WP_TYPE, 'paragraph']);
    expect(blockText(editor, 1)).toBe('World');
  });

  it('splits the line, keeping the text before and after the trigger around the card', () => {
    const editor = createHeadlessEditor('Hello ### World');
    placeCursorAfterText(editor, '###');

    insertWpForTarget(editor, workPackage, { kind: 'block', size: 'm' });

    expect(blockTypes(editor)).toEqual(['paragraph', BLOCK_WP_TYPE, 'paragraph']);
    expect(blockText(editor, 0)).toBe('Hello ');
    expect(blockText(editor, 2)).toBe('World');
  });
});

describe('createWpForTarget', () => {
  // BlockNote's menu has taken "#query" away by the time the item runs,
  // leaving the hashes before the trigger one.
  function pendingCreationAfter(textBefore:string, query:string, target:Parameters<typeof createWpForTarget>[2]) {
    const editor = createHeadlessEditorWithText(textBefore);
    createWpForTarget(editor, query, target);

    const wpid = blockContent(editor).find((node) => node.type === INLINE_WP_TYPE)?.props?.wpid as string;
    return { editor, pending: pendingWorkPackages.get(wpid)! };
  }

  it('opens the create form named after the query', () => {
    const { pending } = pendingCreationAfter('Hello ', '  Redesign   the page ', { kind: 'inline', size: 's' });

    expect(pending).toMatchObject({ mode: 'create', initialSubject: 'Redesign the page' });
  });

  it('puts the created work package in the place of the trigger, at the size it asked for', () => {
    const { editor, pending } = pendingCreationAfter('Hello #', 'Redesign', { kind: 'inline', size: 'xs' });

    pending.onResolve(workPackage);

    expect(blockContent(editor)).toMatchObject([
      { type: 'text', text: 'Hello ' },
      { type: INLINE_WP_TYPE, props: { wpid: '1', size: 'xs', displayId: '1' } },
      { type: 'text', text: ' ' },
    ]);
  });

  it('puts a block card in the place of a block trigger', () => {
    const { editor, pending } = pendingCreationAfter('###', 'Redesign', { kind: 'block', size: 'm' });

    pending.onResolve(workPackage);

    expect(blockTypes(editor)).toEqual([BLOCK_WP_TYPE, 'paragraph']);
    expect(editor.document[0].props).toMatchObject({ wpid: 1, size: 'm' });
    expect(nthInlineWpPosition(editor)).toBe(-1);
  });

  it('gives the typed text back when the form is cancelled', () => {
    const { editor, pending } = pendingCreationAfter('Hello #', 'Redesign', { kind: 'inline', size: 'xs' });

    pending.onCancel();

    expect(blockContent(editor)).toMatchObject([{ type: 'text', text: 'Hello ##Redesign' }]);
  });
});
