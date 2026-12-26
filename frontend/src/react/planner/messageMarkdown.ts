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

import { computeWorkPackageAttributeExternalData } from '@openproject/blocknote-extensions/server';
import { escape } from 'lodash-es';

interface Node {
  type?:string;
  text?:string;
  props?:Record<string, unknown>;
  styles?:Record<string, unknown>;
}

const NESTED = ['content', 'children', 'rows', 'cells'];
const text = (value:string):Node => ({ type: 'text', text: value, styles: {} });

/** The macros that work packages are linked with elsewhere, by how much the link shows. */
function workPackageMacro({ wpid, displayId, size }:Record<string, unknown>):string {
  // Nothing has been picked yet.
  if (!/^\d+$/.test(String(wpid))) { return ''; }

  const prefix = { xxs: '#', xs: '##' }[String(size)] ?? '###';

  return `${prefix}${String(displayId === '' || displayId === undefined ? wpid : displayId)}`;
}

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
      return { type: 'paragraph', content: [text(workPackageMacro(node.props!))] };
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
