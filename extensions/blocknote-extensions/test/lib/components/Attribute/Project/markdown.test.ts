// @vitest-environment jsdom
import { describe, expect, it } from 'vitest';
import { BlockNoteEditor, BlockNoteSchema } from '@blocknote/core';
import * as client from '../../../../../lib';
import * as server from '../../../../../lib/server';

const schemas = {
  client: BlockNoteSchema.create().extend({
    blockSpecs: { openProjectProjectAttributeBlock: client.openProjectProjectAttributeBlockSpec() },
    inlineContentSpecs: { openProjectProjectAttributeInline: client.openProjectProjectAttributeInlineSpec },
  }),
  server: BlockNoteSchema.create().extend({
    blockSpecs: { openProjectProjectAttributeBlock: server.openProjectProjectAttributeStaticBlockSpec() },
    inlineContentSpecs: { openProjectProjectAttributeInline: server.openProjectProjectAttributeStaticInlineSpec },
  }),
};

const attribute = (kind:'Inline' | 'Block', projectId:string, name:string, display:string) => ({
  type: `openProjectProjectAttribute${kind}`,
  props: { projectId, identifier: 'apollo', attribute: name, display },
});

const document = [
  {
    type: 'paragraph',
    content: ['Owned by ', attribute('Inline', '11', 'Budget owner', 'value'), ', ', attribute('Inline', '11', 'status', 'both')],
  },
  attribute('Block', '11', 'description', 'value'),
  { type: 'paragraph', content: 'After' },
];

describe.each(['client', 'server'] as const)('project attributes in the %s schema', (side) => {
  const editor = () => BlockNoteEditor.create({ schema: schemas[side] });

  it('are exported to markdown as attribute macros', async () => {
    const markdown = await editor().blocksToMarkdownLossy(document as never);

    expect(markdown.trim()).toBe(
      'Owned by projectValue:apollo:"Budget owner", projectLabel:apollo:"status": projectValue:apollo:"status"'
      + '\n\nprojectValue:apollo:"description"\n\nAfter',
    );
  });

  it('are left out of the export while they are still being inserted', async () => {
    const line = { type: 'paragraph', content: ['Before ', attribute('Inline', 'pending:1', '', 'value')] };

    expect((await editor().blocksToMarkdownLossy([line] as never)).trim()).toBe('Before');
  });

  it('come back from their own external HTML', async () => {
    const html = await editor().blocksToHTMLLossy(document as never);
    const [line, block] = await editor().tryParseHTMLToBlocks(html);

    expect(line.content).toMatchObject([{ type: 'text' }, attribute('Inline', '11', 'Budget owner', 'value'), { type: 'text' }, attribute('Inline', '11', 'status', 'both')]);
    expect(block).toMatchObject(attribute('Block', '11', 'description', 'value'));
  });
});
