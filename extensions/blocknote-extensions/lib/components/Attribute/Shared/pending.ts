import type { AnyEditor } from '../../../editorTypes';
import { createPendingRegistry } from '../../../utils/pending';
import { insertBlockInLine } from '../../../utils/blockInLine';
import { findPendingInline, inPlaceHandlers, insertPendingInline, rangeWithSpacer } from '../../../utils/pendingInline';
import { DEFAULT_ATTRIBUTE_DISPLAY } from './display';
import type { AttributeSource } from './source';
import type { AttributeChoice, AttributeNodeKind, AttributeResource } from './types';

export interface AttributeInsertion {
  choice:AttributeChoice;
  kind:AttributeNodeKind;
}

export const pendingAttributes = createPendingRegistry<AttributeInsertion>();

export function insertPendingAttribute<Resource extends AttributeResource>(editor:AnyEditor, source:AttributeSource<Resource>):void {
  const type = source.inlineType;

  insertPendingInline(editor, pendingAttributes, {
    type,
    props: (id) => source.propsOf({ id, displayId: '', attribute: '', display: DEFAULT_ATTRIBUTE_DISPLAY }),
    entry: (pendingId) => {
      const inline = inPlaceHandlers(editor, type, pendingId, ({ choice }:AttributeInsertion) => source.propsOf(choice));
      return {
        onResolve: (insertion) => {
          if (insertion.kind === 'inline') inline.onResolve(insertion);
          else replaceWithBlock(editor, source, pendingId, insertion.choice);
        },
        onCancel: inline.onCancel,
      };
    },
  });
}

function replaceWithBlock<Resource extends AttributeResource>(
  editor:AnyEditor,
  source:AttributeSource<Resource>,
  pendingId:string,
  choice:AttributeChoice,
):void {
  const found = findPendingInline(editor.prosemirrorState.doc, pendingId, source.inlineType);
  if (!found) return;

  editor.focus();
  const [from, to] = rangeWithSpacer(editor.prosemirrorState.doc, found);
  insertBlockInLine(editor, { from, to }, { type: source.blockType, props: source.propsOf(choice) });
}
