import { describe, expect, it, vi } from 'vitest';
import { page, userEvent } from 'vitest/browser';
import { BlockNoteSchema } from '@blocknote/core';
import {
  openProjectProjectAttributeBlockSpec,
  openProjectProjectAttributeInlineSpec,
  openProjectWorkPackageAttributeBlockSpec,
  openProjectWorkPackageAttributeInlineSpec,
} from '../../../../lib';
import { pasteFromCKEditor, pasteHtml, type EditorDocument } from '../../../helpers/attributeHelpers';
import { renderEditor } from '../../../helpers/renderEditor';

const INLINE = 'openProjectProjectAttributeInline';
const BLOCK = 'openProjectProjectAttributeBlock';
const WORK_PACKAGE_INLINE = 'openProjectWorkPackageAttributeInline';
const WORK_PACKAGE_BLOCK = 'openProjectWorkPackageAttributeBlock';

const apollo = { projectId: '11', identifier: 'apollo' };

async function renderEmptyEditor(schema?:unknown):Promise<EditorDocument> {
  let editor!:EditorDocument;
  renderEditor({ schema, onEditor: (created) => { editor = created; } });
  await userEvent.click(page.getByRole('textbox'));
  return editor;
}

function lines({ document }:EditorDocument) {
  return document.map(({ type, content }) => (
    content ? content.map((node) => ('text' in node ? node.text : `[${node.type}]`)).join('') : `[${type}]`
  ));
}

const inlineProps = ({ document }:EditorDocument) => document
  .flatMap(({ content }) => content ?? [])
  .filter(({ type }) => type === INLINE)
  .map(({ props }) => props);

describe('Pasting project attribute macros from CKEditor', () => {
  it.each([
    ['an identifier', 'projectValue:apollo:status', { attribute: 'status', display: 'value' }],
    ['a numeric id', 'projectLabel:11:status', { attribute: 'status', display: 'label' }],
    ['a quoted identifier and custom field', 'projectValue:"apollo":"Budget owner"', { attribute: 'Budget owner', display: 'value' }],
    ['the label and value of one attribute', 'projectLabel:apollo:status: projectValue:apollo:status', { attribute: 'status', display: 'both' }],
  ])('turns a macro with %s into an attribute', async (_, macro, expected) => {
    const editor = await renderEmptyEditor();

    pasteFromCKEditor(macro);

    await vi.waitFor(() => expect(inlineProps(editor)).toEqual([{ ...apollo, ...expected }]));
  });

  it('turns a long text macro into a block', async () => {
    const editor = await renderEmptyEditor();

    pasteFromCKEditor('Goal projectValue:apollo:description reached');

    await vi.waitFor(() => expect(lines(editor)).toEqual(['Goal ', `[${BLOCK}]`, 'reached']));
    await expect.element(page.getByText('To the moon')).toBeVisible();
  });

  it('keeps a macro as text if its project or attribute is unknown, or if it names no project', async () => {
    const editor = await renderEmptyEditor();
    const unresolved = 'projectValue:nowhere:status projectValue:schema:name projectValue:apollo:Region projectValue:status';

    pasteFromCKEditor(`${unresolved} projectValue:apollo:status`);

    await vi.waitFor(() => expect(lines(editor)).toEqual([`${unresolved} [${INLINE}]`]));
  });

  it('keeps a macro in inline code as text, as OpenProject does', async () => {
    const editor = await renderEmptyEditor();
    const macro = 'projectValue:apollo:status';

    pasteHtml(`<p><code>${macro}</code> shows ${macro}</p>`, `${macro} shows ${macro}`);

    await vi.waitFor(() => expect(lines(editor)).toEqual([`${macro} shows [${INLINE}]`]));
  });

  it('converts macros of projects and work packages in one line, around a long text', async () => {
    const editor = await renderEmptyEditor();

    pasteFromCKEditor('A projectValue:apollo:status workPackageValue:321:description projectValue:apollo:name workPackageValue:321:status');

    await vi.waitFor(() => expect(lines(editor)).toEqual([
      `A [${INLINE}] `,
      `[${WORK_PACKAGE_BLOCK}]`,
      `[${INLINE}] [${WORK_PACKAGE_INLINE}]`,
    ]));
  });

  it('does not take a work package for the project with the same id', async () => {
    const editor = await renderEmptyEditor();

    pasteFromCKEditor('projectValue:11:status workPackageValue:11:status');

    await vi.waitFor(() => expect(lines(editor)).toEqual([`[${INLINE}] workPackageValue:11:status`]));
  });

  it('works in a schema that only has project attributes', async () => {
    const editor = await renderEmptyEditor(BlockNoteSchema.create().extend({
      blockSpecs: { [BLOCK]: openProjectProjectAttributeBlockSpec() },
      inlineContentSpecs: { [INLINE]: openProjectProjectAttributeInlineSpec },
    }));

    pasteFromCKEditor('projectValue:apollo:status');

    await vi.waitFor(() => expect(lines(editor)).toEqual([`[${INLINE}]`]));
  });

  it('keeps a long text macro as text where the schema has no block for it', async () => {
    const editor = await renderEmptyEditor(BlockNoteSchema.create().extend({
      blockSpecs: { [WORK_PACKAGE_BLOCK]: openProjectWorkPackageAttributeBlockSpec() },
      inlineContentSpecs: { [INLINE]: openProjectProjectAttributeInlineSpec },
    }));

    pasteFromCKEditor('projectValue:apollo:description projectValue:apollo:status');

    await vi.waitFor(() => expect(lines(editor)).toEqual([`projectValue:apollo:description [${INLINE}]`]));
  });

  it('leaves the macros of projects alone where the schema has no project attributes', async () => {
    const editor = await renderEmptyEditor(BlockNoteSchema.create().extend({
      blockSpecs: { [WORK_PACKAGE_BLOCK]: openProjectWorkPackageAttributeBlockSpec() },
      inlineContentSpecs: { [WORK_PACKAGE_INLINE]: openProjectWorkPackageAttributeInlineSpec },
    }));

    pasteFromCKEditor('projectValue:apollo:status workPackageValue:321:status');

    await vi.waitFor(() => expect(lines(editor)).toEqual([`projectValue:apollo:status [${WORK_PACKAGE_INLINE}]`]));
  });
});
