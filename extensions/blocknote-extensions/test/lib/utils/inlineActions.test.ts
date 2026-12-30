// @vitest-environment jsdom
import { describe, it, expect } from 'vitest';
import {
  removeInlineNodeAt,
  promoteInlineWpToBlockAt,
  convertBlockToInlineWp,
} from '../../../lib/utils/inlineActions';
import { BLOCK_WP_TYPE, INLINE_WP_TYPE } from '../../../lib/utils/nodeTypes';
import {
  blockContent,
  blockTypes,
  inlineWpContent,
  createHeadlessEditor,
  createHeadlessEditorWithBlocks,
  nthInlineWpPosition,
  textContent,
} from '../../helpers/headlessEditor';

describe('removeInlineNodeAt', () => {
  it('removes exactly the inline WP at the given position', () => {
    const editor = createHeadlessEditor([inlineWpContent('1'), textContent(' between '), inlineWpContent('1')]);

    removeInlineNodeAt(editor, nthInlineWpPosition(editor, 1));

    const content = blockContent(editor);
    const inlineWps = content.filter((n) => n.type === INLINE_WP_TYPE);
    expect(inlineWps).toHaveLength(1);
    expect(content[0].type).toBe(INLINE_WP_TYPE);
  });

  it('does nothing when the position does not hold an inline WP', () => {
    const editor = createHeadlessEditor([textContent('abc'), inlineWpContent('1')]);
    const before = JSON.stringify(editor.document);

    removeInlineNodeAt(editor, 1);

    expect(JSON.stringify(editor.document)).toBe(before);
  });
});

describe('promoteInlineWpToBlockAt', () => {
  it('replaces a lone inline WP with a block card', () => {
    const editor = createHeadlessEditor([inlineWpContent('7')]);

    promoteInlineWpToBlockAt(editor, nthInlineWpPosition(editor, 0), 'm');

    const blocks = editor.document;
    expect(blocks[0].type).toBe(BLOCK_WP_TYPE);
    expect(blocks[0].props).toMatchObject({ wpid: 7, size: 'm' });
  });

  it('keeps content before the inline WP in the original paragraph', () => {
    const editor = createHeadlessEditor([textContent('before '), inlineWpContent('7')]);

    promoteInlineWpToBlockAt(editor, nthInlineWpPosition(editor, 0), 'm');

    const blocks = editor.document;
    expect(blocks[0].type).toBe('paragraph');
    expect(blockContent(editor, 0)[0].text).toBe('before ');
    expect(blocks[1].type).toBe(BLOCK_WP_TYPE);
  });

  it('moves content after the inline WP into a new paragraph below the block', () => {
    const editor = createHeadlessEditor([textContent('before '), inlineWpContent('7'), textContent(' after')]);

    promoteInlineWpToBlockAt(editor, nthInlineWpPosition(editor, 0), 'l');

    const blocks = editor.document;
    expect(blocks[0].type).toBe('paragraph');
    expect(blocks[1].type).toBe(BLOCK_WP_TYPE);
    expect(blocks[2].type).toBe('paragraph');
    expect(blockContent(editor, 2)[0].text).toBe('after');
  });

  it('keeps the type of the line on both sides of the block', () => {
    const editor = createHeadlessEditorWithBlocks([
      { type: 'heading', props: { level: 2 }, content: [textContent('before '), inlineWpContent('7'), textContent(' after')] },
    ]);

    promoteInlineWpToBlockAt(editor, nthInlineWpPosition(editor, 0), 'm');

    expect(blockTypes(editor)).toEqual(['heading', BLOCK_WP_TYPE, 'heading']);
  });

  it('promotes the correct inline WP when identical inline WPs share the paragraph', () => {
    const editor = createHeadlessEditor([inlineWpContent('7'), textContent(' mid '), inlineWpContent('7'), textContent(' tail')]);

    promoteInlineWpToBlockAt(editor, nthInlineWpPosition(editor, 1), 'm');

    const blocks = editor.document;
    // First inline WP stays inline in the first paragraph.
    const firstParagraphInlineWps = blockContent(editor, 0).filter(
      (n) => n.type === INLINE_WP_TYPE
    );
    expect(firstParagraphInlineWps).toHaveLength(1);
    expect(blocks[1].type).toBe(BLOCK_WP_TYPE);
    expect(blockContent(editor, 2)[0].text).toBe('tail');
  });

  it('does nothing for a pending (non-numeric) wpid', () => {
    const editor = createHeadlessEditor([inlineWpContent('pending:x')]);
    const before = JSON.stringify(editor.document);

    promoteInlineWpToBlockAt(editor, nthInlineWpPosition(editor, 0), 'm');

    expect(JSON.stringify(editor.document)).toBe(before);
  });
});

describe('convertBlockToInlineWp', () => {
  it('replaces the block card with an inline WP paragraph', () => {
    const editor = createHeadlessEditorWithBlocks([
      { type: BLOCK_WP_TYPE, props: { wpid: 7, size: 'm', displayId: '7' } },
    ]);
    const blockId = editor.document[0].id;

    convertBlockToInlineWp(editor, blockId, 7, 'xs');

    const blocks = editor.document;
    expect(blocks[0].type).toBe('paragraph');
    expect(blockContent(editor, 0)[0]).toMatchObject({
      type: INLINE_WP_TYPE,
      props: { wpid: '7', size: 'xs' },
    });
  });
});
