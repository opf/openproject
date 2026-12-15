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

import { announce } from '@primer/live-region-element';
import { WorkPackageViewRelationColumnsService } from 'core-app/features/work-packages/routing/wp-view-base/view-services/wp-view-relation-columns.service';
import { WorkPackageViewHierarchiesService } from 'core-app/features/work-packages/routing/wp-view-base/view-services/wp-view-hierarchy.service';
import { relationCellIndicatorClassName } from '../builders/relation-cell-builder';
import type { RenderedOccurrence } from '../rendered-occurrence-ledger';
import type { WorkPackageTable } from '../wp-fast-table';
import type { RowKind } from '../handlers/state/keyboard/focus-position';
import { occurrenceRowKind } from './structural-rows';

/** The row's navigation category, or null when the occurrence is excluded from keyboard navigation. */
export function rowKindOf(occurrence:RenderedOccurrence):RowKind|null {
  const kind = occurrenceRowKind(occurrence);
  return kind === 'placeholder' ? null : kind;
}

export function expansionStateOf(
  table:WorkPackageTable,
  hierarchies:WorkPackageViewHierarchiesService,
  occurrence:RenderedOccurrence,
  kind:RowKind,
):boolean|null {
  if (kind === 'groupHeader') {
    return !table.workPackageViewCollapsedGroupsService.config.state[occurrence.groupIdentifier ?? ''];
  }

  if (kind === 'workPackage' && occurrence.element?.dataset.expandable !== undefined) {
    return !hierarchies.collapsed(occurrence.workPackageId!);
  }

  return null;
}

export function announceRowExpansion(table:WorkPackageTable, row:HTMLElement|null|undefined):void {
  if (!row) return;

  const id = row.dataset.workPackageId;
  if (!id || row.dataset.expandable === undefined) return;

  const buttons = row.querySelectorAll(`.${relationCellIndicatorClassName}`);
  if (!buttons.length) return;

  const occurrence = table.ledger.byKey(row.dataset.occurrenceKey ?? '');
  if (!occurrence) return;

  const hierarchies = table.injector.get(WorkPackageViewHierarchiesService);
  const hierarchyExpanded = expansionStateOf(table, hierarchies, occurrence, 'workPackage');
  const relations = table.injector.get(WorkPackageViewRelationColumnsService);
  const expanded = relations.getExpandFor(id);
  const messages = [table.I18n.t(hierarchyExpanded
    ? 'js.work_packages.table.expansion.hierarchy_expanded'
    : 'js.work_packages.table.expansion.hierarchy_collapsed')];

  buttons.forEach((button) => {
    const columnId = button.closest('td')?.dataset.columnId;
    const column = columnId && relations.wpTableColumns.findById(columnId);
    if (!column) return;

    const key = expanded === columnId
      ? 'js.work_packages.table.expansion.relation_expanded'
      : 'js.work_packages.table.expansion.relation_collapsed';
    messages.push(table.I18n.t(key, { column: column.name }));
  });

  void announce(messages.join(' '));
}
