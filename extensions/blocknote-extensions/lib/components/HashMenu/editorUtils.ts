import type { Node } from 'prosemirror-model';
import type { AnyEditor } from '../../editorTypes';
import type { WorkPackage } from '../../openProjectTypes';
import { inlineWpContentOf } from '../../utils/inlineActions';
import { insertBlockInLine } from '../../utils/blockInLine';
import { insertPendingInline, removePendingInline } from '../../utils/pendingInline';
import { BLOCK_WP_TYPE, INLINE_WP_TYPE } from '../../utils/nodeTypes';
import { subjectOf } from '../../utils/subject';
import { pendingWorkPackages } from '../WorkPackage/Inline/pending';
import type { PendingWorkPackage } from '../WorkPackage/Inline/pending';
import type { BlockWpSize, InlineWpSize } from '../WorkPackage/Shared/types';
import type { HashTarget } from './hashTrigger';

export function insertWpForTarget(
  editor:AnyEditor,
  workPackage:WorkPackage,
  target:HashTarget
):void {
  if (target.kind === 'inline') insertInlineWp(editor, workPackage, target.size);
  else if (target.kind === 'block') insertWpBlockCard(editor, workPackage, target.size);
}

export function createWpForTarget(
  editor:AnyEditor,
  query:string,
  target:HashTarget
):void {
  insertPendingInline(editor, pendingWorkPackages, {
    type: INLINE_WP_TYPE,
    props: (pendingId) => ({ wpid: pendingId }),
    withSpacer: false,
    entry: (pendingId):PendingWorkPackage => ({
      onResolve: (workPackage) => replacePendingInlineWp(editor, pendingId, () => insertWpForTarget(editor, workPackage, target)),
      onCancel: () => replacePendingInlineWp(editor, pendingId, () => restoreHashQuery(editor, query)),
      mode: 'create',
      initialSubject: subjectOf(query),
    }),
  });
}

// The cursor stays right behind the pending inline WP while the form is open, so
// removing the inline WP leaves it where the replacement belongs.
function replacePendingInlineWp(editor:AnyEditor, pendingId:string, insertReplacement:() => void):void {
  editor.focus();
  editor.transact(() => {
    if (removePendingInline(editor, pendingId, INLINE_WP_TYPE)) insertReplacement();
  });
}

/**
 * Inserts an inline WP followed by a trailing space at the cursor, then removes any
 * leftover trigger hashes immediately before it.
 *
 * `insertInlineContent` leaves the cursor directly after the space, which is
 * exactly where we want it. We deliberately avoid placing the cursor with a
 * separate selection transaction — under real-time collaboration
 * (Yjs/Hocuspocus) any selection change dispatched after the menu insertion
 * leaves the editor in a state where the following native keyboard input
 * (e.g. Backspace) is silently dropped.
 */
export function insertInlineWp(
  editor:AnyEditor,
  workPackage:WorkPackage,
  size:InlineWpSize
):void {
  insertInlineWpAtCursor(editor, workPackage, size, { withTrailingSpace: true });
  editor.focus();
}

function insertWpBlockCard(
  editor:AnyEditor,
  workPackage:WorkPackage,
  size:BlockWpSize
):void {
  const props = { wpid: workPackage.id, size, displayId: workPackage.displayId };
  editor.transact((tr) => {
    const to = tr.selection.from;
    insertBlockInLine(editor, { from: triggerStartBefore(tr.doc, to), to }, { type: BLOCK_WP_TYPE, props });
  });
}

function insertInlineWpAtCursor(
  editor:AnyEditor,
  workPackage:WorkPackage,
  size:InlineWpSize,
  { withTrailingSpace }:{ withTrailingSpace:boolean }
):number {
  const content:unknown[] = [inlineWpContentOf(workPackage, size)];
  if (withTrailingSpace) content.push({ type: 'text', text: ' ', styles: {} });

  const inlineWpPosition = editor.transact((tr) => tr.selection.from);
  (editor.insertInlineContent as (content:unknown[]) => void)(content);

  return removeTriggerBeforeInlineWp(editor, inlineWpPosition);
}

export function restoreHashQuery(editor:AnyEditor, query:string):void {
  (editor.insertInlineContent as (content:unknown[]) => void)([
    { type: 'text', text: `#${query}`, styles: {} },
  ]);
}

/**
 * Removes the leftover trigger hashes (`#`/`##`/`###`) that BlockNote's
 * suggestion menu leaves directly before the inline WP for `##`-and-longer triggers,
 * and returns the inline WP's position afterwards.
 */
export function removeTriggerBeforeInlineWp(editor:AnyEditor, inlineWpPosition:number):number {
  return editor.transact((tr) => {
    if (tr.doc.nodeAt(inlineWpPosition)?.type.name !== INLINE_WP_TYPE) return inlineWpPosition;

    const triggerStart = triggerStartBefore(tr.doc, inlineWpPosition);
    if (triggerStart < inlineWpPosition) tr.delete(triggerStart, inlineWpPosition);
    return triggerStart;
  });
}

function triggerStartBefore(doc:Node, position:number):number {
  const textBefore = doc.resolve(position).nodeBefore?.text ?? '';
  const trigger = /#+$/.exec(textBefore);
  return trigger ? position - trigger[0].length : position;
}
