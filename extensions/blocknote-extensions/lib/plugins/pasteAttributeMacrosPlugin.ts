import { Plugin, PluginKey, type Transaction } from 'prosemirror-state';
import type { Node } from 'prosemirror-model';
import type { AnyEditor } from '../editorTypes';
import { findAttributeMacros, type AttributeMacro } from '../components/Attribute/Shared/macros';
import type { MacroTarget, ResolvedReference } from '../components/Attribute/Shared/macroTarget';
import type { MacroModel } from '../components/Attribute/Shared/types';
import { projectMacroTarget } from '../components/Attribute/Project/macroTarget';
import { workPackageMacroTarget } from '../components/Attribute/WorkPackage/macroTarget';
import { blockIdOf, isBlank, placeBlockInLine } from '../utils/blockInLine';
import { placeCursorAfterBlock } from '../utils/cursor';

export interface PastedRange { from:number; to:number }

interface ConvertibleMacro { macro:AttributeMacro; target:MacroTarget }
interface MacroOccurrence extends ConvertibleMacro { from:number; to:number }

const TARGETS:Record<MacroModel, MacroTarget> = {
  workPackage: workPackageMacroTarget,
  project: projectMacroTarget,
};

export const pasteAttributeMacrosPluginKey = new PluginKey<PastedRange | null>('pasteAttributeMacros');

export function pasteAttributeMacrosPlugin(editor:AnyEditor):Plugin<PastedRange | null> {
  return new Plugin<PastedRange | null>({
    key: pasteAttributeMacrosPluginKey,

    state: {
      init: () => null,
      apply: (tr, pasted) => {
        if (tr.getMeta('uiEvent') === 'paste') return changedRange(tr);
        // Transactions appended to the paste give the pasted blocks their ids.
        if (pasted && tr.getMeta('appendedTransaction')) {
          return { from: tr.mapping.map(pasted.from), to: tr.mapping.map(pasted.to) };
        }
        return null;
      },
    },

    view: () => ({
      update(view, previousState) {
        const pasted = pasteAttributeMacrosPluginKey.getState(view.state);
        if (!pasted || pasted === pasteAttributeMacrosPluginKey.getState(previousState)) return;

        const hostKeys = hostsWithMacros(view.state.doc, pasted);
        if (hostKeys.size > 0) void convertMacros(editor, hostKeys);
      },
    }),
  });
}

function changedRange(tr:Transaction):PastedRange | null {
  let from = Infinity;
  let to = -Infinity;
  tr.mapping.maps.forEach((map, index) => {
    const later = tr.mapping.slice(index + 1);
    map.forEach((_oldStart, _oldEnd, newStart, newEnd) => {
      from = Math.min(from, later.map(newStart, -1));
      to = Math.max(to, later.map(newEnd, 1));
    });
  });
  return from <= to ? { from, to } : null;
}

interface MacroHost { key:string; node:Node; position:number }

function isMacroHost(node:Node):boolean {
  return node.isTextblock && !node.type.spec.code;
}

function isInlineCode(node:Node):boolean {
  return node.marks.some((mark) => mark.type.name === 'code');
}

// Positions do not survive collaboration updates, which replace the whole
// document, so a line is known by its block and its place in it: a table
// cell has no id of its own.
function forEachMacroHost(doc:Node, visit:(host:MacroHost) => void):void {
  doc.descendants((node, position) => {
    const id = blockIdOf(node);
    const content = node.firstChild;
    if (!id || !content) return true;

    const contentStart = position + 1;
    if (isMacroHost(content)) {
      visit({ key: `${id}:0`, node: content, position: contentStart });
      return true;
    }

    let line = 0;
    content.descendants((child, offset) => {
      if (!isMacroHost(child)) return true;
      visit({ key: `${id}:${line}`, node: child, position: contentStart + 1 + offset });
      line += 1;
      return false;
    });
    return true;
  });
}

function convertibleMacros(node:Node):ConvertibleMacro[] {
  return findAttributeMacros(node.textContent)
    .map((macro) => ({ macro, target: TARGETS[macro.model] }))
    .filter(({ target }) => target.inlineType in node.type.schema.nodes);
}

function referenceKey({ model, reference, attribute }:AttributeMacro):string {
  return JSON.stringify([model, reference, attribute]);
}

function hostsWithMacros(doc:Node, { from, to }:PastedRange):Set<string> {
  const keys = new Set<string>();
  forEachMacroHost(doc, ({ key, node, position }) => {
    const overlaps = position < to && position + node.nodeSize > from;
    if (overlaps && convertibleMacros(node).length > 0) keys.add(key);
  });
  return keys;
}

function macrosInHosts(doc:Node, keys:Set<string>):MacroOccurrence[] {
  const occurrences:MacroOccurrence[] = [];
  forEachMacroHost(doc, ({ key, node, position }) => {
    if (!keys.has(key)) return;
    node.forEach((child, offset) => {
      if (isInlineCode(child)) return;
      for (const { macro, target } of convertibleMacros(child)) {
        const from = position + 1 + offset + macro.start;
        occurrences.push({ macro, target, from, to: from + macro.end - macro.start });
      }
    });
  });
  return occurrences;
}

async function convertMacros(editor:AnyEditor, hostKeys:Set<string>):Promise<void> {
  const resolving = new Map<string, Promise<ResolvedReference | null>>();
  for (const { macro, target } of macrosInHosts(editor.prosemirrorState.doc, hostKeys)) {
    const key = referenceKey(macro);
    if (!resolving.has(key)) resolving.set(key, target.resolve(macro));
  }
  const resolved = new Map(await Promise.all(
    [...resolving].map(async ([key, reference]) => [key, await reference] as const)
  ));

  editor.transact((tr) => {
    // Backwards, so that each replacement leaves the positions before it intact.
    for (const { macro, target, from, to } of macrosInHosts(tr.doc, hostKeys).reverse()) {
      const resolvedReference = resolved.get(referenceKey(macro));
      if (!resolvedReference) continue;

      const { kind, ...reference } = resolvedReference;
      const props = target.propsOf({ ...reference, display: macro.display });
      if (kind === 'inline') tr.replaceWith(from, to, editor.pmSchema.nodes[target.inlineType].create(props));
      else if (canHoldBlock(tr, from, target.blockType)) {
        const caretBelow = belongsCaretBelow(tr, from, to);
        const blockId = placeBlockInLine(editor, { from, to }, { type: target.blockType, props });
        // The block itself takes no text.
        if (caretBelow) placeCursorAfterBlock(editor, blockId);
      }
    }
  });
}

function belongsCaretBelow({ doc, selection }:Transaction, from:number, to:number):boolean {
  const $from = doc.resolve(from);
  const line = $from.parent.content;
  const afterMacro = line.cut($from.parentOffset + to - from);
  const startsLine = isBlank(line.cut(0, $from.parentOffset));
  const caret = selection.from;

  return selection.empty && isBlank(afterMacro)
    && (startsLine ? caret >= from : caret > from) && caret <= $from.end();
}

function canHoldBlock({ doc }:Transaction, position:number, blockType:string):boolean {
  return blockType in doc.type.schema.nodes && blockIdOf(doc.resolve(position).node(-1)) !== undefined;
}
