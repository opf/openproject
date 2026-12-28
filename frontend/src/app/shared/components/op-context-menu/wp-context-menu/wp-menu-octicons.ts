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

import type { OcticonComponentType } from '@openproject/octicons-angular';
import type { OpContextMenuItem } from 'core-app/shared/components/op-context-menu/op-context-menu.types';
import {
  ClockIconComponent,
  ColumnsIconComponent,
  DashIconComponent,
  DownloadIconComponent,
  DuplicateIconComponent,
  EyeIconComponent,
  GearIconComponent,
  HashIconComponent,
  LinkIconComponent,
  MarkdownIconComponent,
  OpBudgetIconComponent,
  OpCopyToProjectIconComponent,
  OpCustomFieldsIconComponent,
  OpFileAtomIconComponent,
  OpGroupIconComponent,
  OpIndentIconComponent,
  OpMoveIconComponent,
  OpOutdentIconComponent,
  OpPdfDescriptionIconComponent,
  OpRelationFollowsIconComponent,
  OpRelationNewChildIconComponent,
  OpRelationsIconComponent,
  OpSaveIconComponent,
  OpSortByIconComponent,
  OpViewFullscreenIconComponent,
  OpViewSplitIconComponent,
  PackageDependentsIconComponent,
  PasteIconComponent,
  PencilIconComponent,
  PersonAddIconComponent,
  PlayIconComponent,
  PlusIconComponent,
  StopIconComponent,
  TrashIconComponent,
} from '@openproject/octicons-angular';

const WP_MENU_OCTICONS = {
  'icon-budget': OpBudgetIconComponent,
  'icon-clipboard': PasteIconComponent,
  'icon-code-tag': HashIconComponent,
  'icon-columns': ColumnsIconComponent,
  'icon-copy': DuplicateIconComponent,
  'icon-custom-fields': OpCustomFieldsIconComponent,
  'icon-delete': TrashIconComponent,
  'icon-duplicate': DuplicateIconComponent,
  'icon-edit': PencilIconComponent,
  'icon-export': DownloadIconComponent,
  'icon-export-atom': OpFileAtomIconComponent,
  'icon-export-pdf-with-descriptions': OpPdfDescriptionIconComponent,
  'icon-file-text': MarkdownIconComponent,
  'icon-group-by': OpGroupIconComponent,
  'icon-link': LinkIconComponent,
  'icon-log_time': ClockIconComponent,
  'icon-minus2': DashIconComponent,
  'icon-move': OpMoveIconComponent,
  'icon-paragraph-left': OpOutdentIconComponent,
  'icon-paragraph-right': OpIndentIconComponent,
  'icon-plus': PlusIconComponent,
  'icon-project-types': OpCopyToProjectIconComponent,
  'icon-relation-follows': OpRelationFollowsIconComponent,
  'icon-relation-new-child': OpRelationNewChildIconComponent,
  'icon-relation-precedes': PackageDependentsIconComponent,
  'icon-relations': OpRelationsIconComponent,
  'icon-save': OpSaveIconComponent,
  'icon-settings': GearIconComponent,
  'icon-settings3': GearIconComponent,
  'icon-sort-by': OpSortByIconComponent,
  'icon-time-tracking-start': PlayIconComponent,
  'icon-time-tracking-stop': StopIconComponent,
  'icon-user-plus': PersonAddIconComponent,
  'icon-view-fullscreen': OpViewFullscreenIconComponent,
  'icon-view-split': OpViewSplitIconComponent,
  'icon-watched': EyeIconComponent,
} as const satisfies Record<`icon-${string}`, OcticonComponentType>;

/** The Octicon for a legacy Spot icon class used by work package menu actions, if one is mapped. */
export function wpMenuOcticon(icon:string|undefined):OcticonComponentType|undefined {
  return icon !== undefined && Object.hasOwn(WP_MENU_OCTICONS, icon)
    ? WP_MENU_OCTICONS[icon as keyof typeof WP_MENU_OCTICONS]
    : undefined;
}

/** Swaps the item's legacy icon class for its Octicon; an icon without a mapping is dropped. */
export function withOcticon(item:OpContextMenuItem):OpContextMenuItem {
  const { icon, ...rest } = item;
  const octicon = wpMenuOcticon(icon);
  return octicon ? { ...rest, octicon } : rest;
}
