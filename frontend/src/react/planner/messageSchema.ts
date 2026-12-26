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

import {
  BlockNoteEditor,
  BlockNoteSchema,
  createInlineContentSpec,
  defaultBlockSpecs,
  defaultStyleSpecs,
} from '@blocknote/core';
import {
  openProjectWorkPackageAttributeBlockSpec,
  openProjectWorkPackageAttributeInlineSpec,
  openProjectWorkPackageBlockSpec,
  openProjectWorkPackageInlineSpec,
} from '@openproject/blocknote-extensions';

const mentionSpec = createInlineContentSpec(
  {
    type: 'mention' as const,
    propSchema: { userId: { default: '' }, name: { default: '' } },
    content: 'none' as const,
  },
  {
    render: ({ props }) => {
      const dom = document.createElement('span');
      dom.className = 'planner-message-editor--mention';
      dom.textContent = `@${props.name}`;

      return { dom };
    },
    parse: (element) => (element.matches('mention[data-type="user"]')
      ? { userId: element.dataset.id ?? '', name: (element.textContent ?? '').replace(/^@/, '') }
      : undefined),
  },
);

const { paragraph, heading, bulletListItem, numberedListItem, checkListItem, quote, codeBlock, table, image } = defaultBlockSpecs;
const { bold, italic, strike, code } = defaultStyleSpecs;

/** Texts are stored as Markdown, so this only has what that can express. */
export const messageSchema = BlockNoteSchema.create({
  blockSpecs: { paragraph, heading, bulletListItem, numberedListItem, checkListItem, quote, codeBlock, table, image },
  styleSpecs: { bold, italic, strike, code },
}).extend({
  blockSpecs: {
    openProjectWorkPackageBlock: openProjectWorkPackageBlockSpec(),
    openProjectWorkPackageAttributeBlock: openProjectWorkPackageAttributeBlockSpec(),
  },
  inlineContentSpecs: {
    mention: mentionSpec,
    openProjectWorkPackageInline: openProjectWorkPackageInlineSpec,
    openProjectWorkPackageAttributeInline: openProjectWorkPackageAttributeInlineSpec,
  },
});

export type MessageEditor = BlockNoteEditor<
  typeof messageSchema.blockSchema,
  typeof messageSchema.inlineContentSchema,
  typeof messageSchema.styleSchema
>;
