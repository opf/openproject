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
  searchIconData,
  opViewListIconData,
  commentDiscussionIconData,
  bookIconData,
  checkIconData,
  chevronDownIconData,
  chevronRightIconData,
  chevronUpIconData,
  circleSlashIconData,
  clockIconData,
  columnsIconData,
  dashIconData,
  downloadIconData,
  duplicateIconData,
  eyeIconData,
  gearIconData,
  graphIconData,
  hashIconData,
  infoIconData,
  kebabHorizontalIconData,
  linkIconData,
  lockIconData,
  markdownIconData,
  moveToBottomIconData,
  moveToTopIconData,
  noteIconData,
  opArrowInIconData,
  opBudgetIconData,
  opColumnsLeftIconData,
  opColumnsRightIconData,
  opCopyToProjectIconData,
  opCustomFieldsIconData,
  opFileAtomIconData,
  opGroupIconData,
  opHierarchyIconData,
  opIndentIconData,
  opMoveIconData,
  opOutdentIconData,
  opPdfDescriptionIconData,
  opRelationFollowsIconData,
  opRelationNewChildIconData,
  opRelationsIconData,
  opSaveIconData,
  opSortByIconData,
  opViewFullscreenIconData,
  opViewSplitIconData,
  opWorkPackagesIconData,
  packageDependentsIconData,
  pasteIconData,
  pencilIconData,
  personAddIconData,
  playIconData,
  plusIconData,
  screenFullIconData,
  sortAscIconData,
  sortDescIconData,
  starIconData,
  stopIconData,
  SVGData,
  trashIconData,
  triangleDownIconData,
  xCircleIconData,
  xIconData,
} from '@openproject/octicons-angular';

export const ICON_MAP = {
  'search': searchIconData,
  'op-view-list': opViewListIconData,
  'comment-discussion': commentDiscussionIconData,
  'book': bookIconData,
  'check': checkIconData,
  'chevron-down': chevronDownIconData,
  'chevron-right': chevronRightIconData,
  'chevron-up': chevronUpIconData,
  'circle-slash': circleSlashIconData,
  clock: clockIconData,
  columns: columnsIconData,
  dash: dashIconData,
  download: downloadIconData,
  duplicate: duplicateIconData,
  eye: eyeIconData,
  gear: gearIconData,
  graph: graphIconData,
  hash: hashIconData,
  info: infoIconData,
  'kebab-horizontal': kebabHorizontalIconData,
  link: linkIconData,
  lock: lockIconData,
  markdown: markdownIconData,
  'move-to-bottom': moveToBottomIconData,
  'move-to-top': moveToTopIconData,
  note: noteIconData,
  'op-arrow-in': opArrowInIconData,
  'op-budget': opBudgetIconData,
  'op-columns-left': opColumnsLeftIconData,
  'op-columns-right': opColumnsRightIconData,
  'op-copy-to-project': opCopyToProjectIconData,
  'op-custom-fields': opCustomFieldsIconData,
  'op-file-atom': opFileAtomIconData,
  'op-group': opGroupIconData,
  'op-hierarchy': opHierarchyIconData,
  'op-indent': opIndentIconData,
  'op-move': opMoveIconData,
  'op-outdent': opOutdentIconData,
  'op-pdf-description': opPdfDescriptionIconData,
  'op-relation-follows': opRelationFollowsIconData,
  'op-relation-new-child': opRelationNewChildIconData,
  'op-relations': opRelationsIconData,
  'op-save': opSaveIconData,
  'op-sort-by': opSortByIconData,
  'op-view-fullscreen': opViewFullscreenIconData,
  'op-view-split': opViewSplitIconData,
  'op-work-packages': opWorkPackagesIconData,
  'package-dependents': packageDependentsIconData,
  paste: pasteIconData,
  pencil: pencilIconData,
  'person-add': personAddIconData,
  play: playIconData,
  plus: plusIconData,
  'screen-full': screenFullIconData,
  'sort-asc': sortAscIconData,
  'sort-desc': sortDescIconData,
  star: starIconData,
  stop: stopIconData,
  trash: trashIconData,
  'triangle-down': triangleDownIconData,
  x: xIconData,
  'x-circle': xCircleIconData,
} satisfies Record<string, SVGData>;

export type DynamicIconName = keyof typeof ICON_MAP;

export function isDynamicIconName(name:string):name is DynamicIconName {
  return Object.hasOwn(ICON_MAP, name);
}
