//-- copyright
// OpenProject is an open source project management software.
// Copyright (C) the OpenProject GmbH
//
// This program is free software; you can redistribute it and/or
// modify it under the terms of the GNU General Public License version 3.
//
// OpenProject is a fork of ChiliProject, which is a fork of Redmine. The copyright follows:
// Copyright (C) 2006-2013 Jean-Philippe Lang
// Copyright (C) 2010-2013 the ChiliProject Team
//
// This program is free software; you can redistribute it and/or
// modify it under the terms of the GNU General Public License
// as published by the Free Software Foundation; either version 2
// of the License, or (at your option) any later version.
//
// This program is distributed in the hope that it will be useful,
// but WITHOUT ANY WARRANTY; without even the implied warranty of
// MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
// GNU General Public License for more details.
//
// You should have received a copy of the GNU General Public License
// along with this program. If not, see <https://www.gnu.org/licenses/>.
//
// See COPYRIGHT and LICENSE files for more details.
//++

import { computeWorkPackageAttributeExternalData, computeWorkPackageInlineExternalData } from '@openproject/blocknote-extensions/server';
import { escape } from 'lodash-es';

interface Node {
  type?:string;
  text?:string;
  props?:Record<string, unknown>;
  styles?:Record<string, unknown>;
}

const NESTED = ['content', 'children', 'rows', 'cells'];
const text = (value:string):Node => ({ type: 'text', text: value, styles: {} });

/** Empty as long as nothing has been picked. */
const workPackageMacro = (props:object) => computeWorkPackageInlineExternalData(props)?.text ?? '';

const attributeMacro = (props:object) => computeWorkPackageAttributeExternalData(props)?.text ?? '';

function mentionTag({ userId, name }:Record<string, unknown>):string {
  const label = escape(`@${String(name)}`);

  return `<mention class="mention" data-id="${escape(String(userId))}" data-type="user" data-text="${label}">${label}</mention>`;
}

function convertNode(node:Node):unknown {
  switch (node.type) {
    case 'mention':
      return text(mentionTag(node.props!));
    case 'openProjectWorkPackageInline':
      return text(workPackageMacro(node.props!));
    case 'openProjectWorkPackageBlock':
      return { type: 'paragraph', content: [text(workPackageMacro({ wpid: String(node.props!.wpid), displayId: node.props!.displayId, size: 's' }))] };
    case 'openProjectWorkPackageAttributeInline':
      return text(attributeMacro(node.props!));
    case 'openProjectWorkPackageAttributeBlock':
      return { type: 'paragraph', content: [text(attributeMacro(node.props!))] };
    case 'text':
      // Typed angle brackets are not HTML.
      return node.styles?.code ? node : { ...node, text: node.text!.replace(/</g, '&lt;') };
    case 'codeBlock':
      return node;
    default:
      return Object.fromEntries(
        Object.entries(node).map(([key, value]) => [key, NESTED.includes(key) ? convert(value) : value]),
      );
  }
}

function convert(value:unknown):unknown {
  if (Array.isArray(value)) { return value.map(convert); }

  return value !== null && typeof value === 'object' ? convertNode(value) : value;
}

/** Turns what BlockNote's Markdown export does not know into text that it leaves alone. */
export function toExportableBlocks<T>(blocks:T[]):T[] {
  return convert(blocks) as T[];
}

const REFERENCE = String.raw`(\d+|[A-Z][A-Z0-9_]*-\d+)`;
const LINK = String.raw`(?<![\w&#/-])(?<hashes>#{1,3})(?<id>${REFERENCE})(?![\w-])`;
const ATTRIBUTE = String.raw`:(?<reference>${REFERENCE}):(?:"(?<quoted>[^"]+)"|(?<plain>[^":\s.]+))`;
const VALUE = String.raw`(?<!\w)workPackage(?<kind>Label|Value)${ATTRIBUTE}`;
const MACRO = new RegExp(`${LINK}|${VALUE}`, 'g');
const SIZES = ['xxs', 'xs', 's'];

function macroNode({ hashes, id, kind, reference, quoted, plain }:Record<string, string>):Node {
  if (id) {
    return { type: 'openProjectWorkPackageInline', props: { wpid: id, displayId: id, size: SIZES[hashes.length - 1] } };
  }

  return {
    type: 'openProjectWorkPackageAttributeInline',
    props: { wpid: reference, displayId: reference, attribute: quoted ?? plain, display: kind.toLowerCase() },
  };
}

function splitMacros(node:Node):Node[] {
  const source = node.text!;
  const nodes:Node[] = [];
  let end = 0;
  for (const match of source.matchAll(MACRO)) {
    if (match.index > end) { nodes.push({ ...node, text: source.slice(end, match.index) }); }
    nodes.push(macroNode(match.groups!));
    end = match.index + match[0].length;
  }
  if (end < source.length) { nodes.push({ ...node, text: source.slice(end) }); }

  return nodes;
}

function restore(value:unknown):unknown {
  if (Array.isArray(value)) {
    return value.flatMap((item:Node) => (item?.type === 'text' && !item.styles?.code ? splitMacros(item) : [restore(item)]));
  }
  if (value === null || typeof value !== 'object') { return value; }

  const node = value as Node;
  if (node.type === 'codeBlock' || node.type === 'link') { return node; }

  return Object.fromEntries(Object.entries(node).map(([key, nested]) => [key, NESTED.includes(key) ? restore(nested) : nested]));
}

/** Turns the macros in what was parsed from Markdown into what the editor shows for them. */
export function toEditableBlocks<T>(blocks:T[]):T[] {
  return restore(blocks) as T[];
}
