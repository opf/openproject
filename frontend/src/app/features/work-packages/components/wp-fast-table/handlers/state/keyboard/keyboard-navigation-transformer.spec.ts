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

import { onTestFinished } from 'vitest';
import { LiveRegionElement } from '@primer/live-region-element';
import { fireEvent, waitFor, within } from '@testing-library/dom';
import { ChangeDetectorRef, ElementRef, EventEmitter, Injector, runInInjectionContext } from '@angular/core';
import { BehaviorSubject, of, Subject } from 'rxjs';
import { userEvent } from 'vitest/browser';
import { usePlatform } from 'core-common/testing/platform';
import { States } from 'core-app/core/states/states.service';
import { DisplayFieldService } from 'core-app/shared/components/fields/display/display-field.service';
import { TextDisplayField } from 'core-app/shared/components/fields/display/field-types/text-display-field.module';
import { WorkPackageViewCollapsedGroupsService } from 'core-app/features/work-packages/routing/wp-view-base/view-services/wp-view-collapsed-groups.service';
import { WorkPackageViewHierarchiesService } from 'core-app/features/work-packages/routing/wp-view-base/view-services/wp-view-hierarchy.service';
import { WorkPackageViewFocusService } from 'core-app/features/work-packages/routing/wp-view-base/view-services/wp-view-focus.service';
import { FocusHelperService } from 'core-app/shared/directives/focus/focus-helper';
import { WorkPackageContextMenuHelperService } from 'core-app/features/work-packages/components/wp-table/context-menu-helper/wp-context-menu-helper.service';
import { OpActionMenuService } from 'core-app/shared/components/op-context-menu/action-menu/op-action-menu.service';
import { OpActionMenuHost } from 'core-app/shared/components/op-context-menu/op-context-menu.types';
import { QueryColumn } from 'core-app/features/work-packages/components/wp-query/query-column';
import { WorkPackageTableConfiguration } from 'core-app/features/work-packages/components/wp-table/wp-table-configuration';
import { internalContextMenuColumn, internalSortColumn } from '../../../builders/internal-sort-columns';
import {
  buildQuery, buildTable, ConsumerName, consumerConfiguration, TableHarness, TableHarnessOptions,
} from '../../../testing/table-harness';
import { buildGroup, buildWorkPackage } from '../../../testing/work-package-fixture';
import { WorkPackageResource } from 'core-app/features/hal/resources/work-package-resource';
import { WorkPackageStateLinkEvent } from 'core-app/features/work-packages/routing/wp-view-base/event-handling/event-handler-registry';
import { EditFieldHandler } from 'core-app/shared/components/fields/edit/editing-portal/edit-field-handler';
import {
  OpEditingPortalChangesetToken,
  OpEditingPortalHandlerToken,
  OpEditingPortalSchemaToken,
} from 'core-app/shared/components/fields/edit/edit-field.component';
import { DatePickerEditFieldComponent } from 'core-app/shared/components/fields/edit/field-types/date-picker-edit-field.component';
import { OpModalService } from 'core-app/shared/components/modal/modal.service';
import { TimezoneService } from 'core-app/core/datetime/timezone.service';
import { DeviceService } from 'core-app/core/browser/device.service';
import { wpOccurrenceKey } from '../../../rendered-occurrence-ledger';
import { WorkPackageTable } from '../../../wp-fast-table';
import { TableHandlerRegistry } from '../../table-handler-registry';
import { KeyboardNavigation } from './keyboard-navigation-transformer';
import { headerRowKey, totalsRowKey } from '../../../row-keys';
import { expansionStateOf } from '../../../helpers/row-expansion';
import { insideGrid, isNavigableColumn, navigableCells, skippedCellAttribute } from './roving-tabindex';

class TableDateField extends DatePickerEditFieldComponent {}

class AnchorDisplayField extends TextDisplayField {
  public render(element:HTMLElement, displayText:string):void {
    const link = document.createElement('a');
    link.href = '#';
    link.textContent = displayText;
    element.appendChild(link);
  }
}

const newStatus = { href: '/api/v3/statuses/1' };
const inProgressStatus = { href: '/api/v3/statuses/2' };

const grouped:Partial<TableHarnessOptions> = {
  workPackages: [
    { id: '1', attributes: { status: newStatus } },
    { id: '2', attributes: { status: newStatus } },
    { id: '3', attributes: { status: inProgressStatus } },
  ],
  groups: [
    { value: 'New', href: newStatus.href, count: 2 },
    { value: 'In progress', href: inProgressStatus.href, count: 1 },
  ],
};

const groupedWithSums:Partial<TableHarnessOptions> = {
  ...grouped,
  groups: grouped.groups!.map((group) => ({ ...group, sums: { estimatedTime: 3 } })),
};

describe('KeyboardNavigationTransformer', () => {
  usePlatform();
  const harnesses:TableHarness[] = [];

  const mount = async (options:Partial<TableHarnessOptions> = {}, beforeRender?:(table:TableHarness) => void) => {
    const table = buildTable({
      workPackages: [{ id: '1' }, { id: '2' }, { id: '3' }],
      productionMarkup: true,
      ...options,
      configuration: { inlineCreateEnabled: true, ...options.configuration },
    });
    harnesses.push(table);
    beforeRender?.(table);
    await table.render();
    return table;
  };

  const press = (element:Element, key:string, init:KeyboardEventInit = {}) => fireEvent.keyDown(element, { key, ...init });

  const pressActive = (key:string, init:KeyboardEventInit = {}) => press(document.activeElement!, key, init);

  const navigation = (table:TableHarness):KeyboardNavigation => table.table.keyboardNavigation;

  const resource = (table:TableHarness, id:string) => table.injector.get(States).workPackages.get(id).value!;

  const cell = (row:HTMLTableRowElement, index:number) => navigableCells(row)[index];

  const selectedIds = (table:TableHarness) => table.selection.getSelectedWorkPackageIds().sort();

  const focusFromOutside = (element:HTMLElement) => {
    const outside = document.createElement('button');
    document.body.append(outside);
    try {
      outside.focus();
      element.focus();
    } finally {
      outside.remove();
    }
  };

  afterEach(async () => {
    await Promise.all(harnesses.splice(0).map((table) => table.destroy()));
  });

  describe('key matrix on a grid cell', () => {
    const start = async () => {
      const table = await mount();
      navigation(table).focusPosition({ key: wpOccurrenceKey('1'), cell: 0, desiredColumn: 0 });
      return table;
    };

    const withAltGraph = (init:KeyboardEventInit) => {
      const event = new KeyboardEvent('keydown', { bubbles: true, cancelable: true, ...init });
      vi.spyOn(event, 'getModifierState').mockImplementation((key) => key === 'AltGraph');
      return event;
    };

    it('moves down a row with a plain ArrowDown', async () => {
      const table = await start();

      expect(pressActive('ArrowDown')).toBe(false);

      expect(cell(table.row('2'), 0)).toHaveFocus();
    });

    it.each<[string, KeyboardEventInit]>([
      ['Ctrl', { ctrlKey: true }],
      ['Meta', { metaKey: true }],
    ])('moves to the first cell of the first row with %s+Home', async (_name, init) => {
      const table = await start();
      navigation(table).focusPosition({ key: wpOccurrenceKey('3'), cell: 1, desiredColumn: 1 });

      expect(pressActive('Home', init)).toBe(false);

      expect(navigation(table).position).toEqual({ key: headerRowKey, cell: 0, desiredColumn: 0 });
    });

    it.each<[string, KeyboardEventInit]>([
      ['Ctrl', { ctrlKey: true }],
      ['Meta', { metaKey: true }],
      ['Alt', { altKey: true }],
      ['composing', { isComposing: true }],
    ])('ignores a %s arrow', async (_name, init) => {
      const table = await start();

      expect(pressActive('ArrowDown', init)).toBe(true);

      expect(cell(table.row('1'), 0)).toHaveFocus();
    });

    it('ignores an AltGraph arrow', async () => {
      const table = await start();
      const event = withAltGraph({ key: 'ArrowDown' });

      document.activeElement!.dispatchEvent(event);

      expect(event.defaultPrevented).toBe(false);
      expect(cell(table.row('1'), 0)).toHaveFocus();
    });

    it('extends the selection with Shift+ArrowDown', async () => {
      const table = await start();

      expect(pressActive('ArrowDown', { shiftKey: true })).toBe(false);

      expect(cell(table.row('2'), 0)).toHaveFocus();
      expect(selectedIds(table)).toEqual(['2']);
    });
  });

  describe('on a table re-created over the same DOM', () => {
    const recreate = async (options:Partial<TableHarnessOptions> = {}) => {
      const harness = await mount(options);
      const stale = navigation(harness);
      stale.focusPosition({ key: wpOccurrenceKey('1'), cell: null, desiredColumn: null });
      const source = harness.table;
      source.destroy();
      const fresh = new WorkPackageTable(
        harness.injector, source.tableAndTimelineContainer, source.scrollContainer,
        source.tbody, source.timelineBody, source.timelineController, source.configuration,
      );
      new TableHandlerRegistry(harness.injector).attachTo({
        workPackageTable: fresh,
        itemClicked: new EventEmitter<{ workPackageId:string, double:boolean }>(),
        stateLinkClicked: new EventEmitter<WorkPackageStateLinkEvent>(),
      });
      await harness.render();
      fresh.keyboardNavigation.focusPosition({ key: wpOccurrenceKey('2'), cell: 0, desiredColumn: 0 });
      return { harness, stale, fresh };
    };

    const elsewhere = { key: wpOccurrenceKey('3'), cell: null, desiredColumn: null };

    it.each<[string, (stale:KeyboardNavigation, harness:TableHarness) => unknown]>([
      ['returnFocus', (stale) => stale.returnFocus(elsewhere)],
      ['returnFocusFromMenu', (stale) => stale.returnFocusFromMenu(elsewhere)],
      ['focusPosition', (stale) => stale.focusPosition(elsewhere)],
      ['focusEditor', (stale) => stale.focusEditor({} as EditFieldHandler)],
      ['repaintCurrentPosition', (stale) => stale.repaintCurrentPosition()],
      ['adoptOverlay', (stale) => stale.adoptOverlay(document.createElement('div'))],
      ['recordPosition', (stale) => stale.recordPosition(elsewhere)],
      ['rememberWorkPackageAfterRender', (stale) => stale.rememberWorkPackageAfterRender('3')],
      ['positionOfCell', (stale, harness) => stale.positionOfCell(cell(harness.row('3'), 0))],
      ['originForControl', (stale, harness) => stale.originForControl(cell(harness.row('3'), 0))],
      ['elementAt', (stale) => stale.elementAt(elsewhere)],
      ['navigateFrom', (stale) => stale.navigateFrom(elsewhere, 'ArrowUp')],
      ['captureOwnership', (stale) => stale.captureOwnership(false)],
    ])('does nothing on a destroyed table: %s', async (_name, call) => {
      const { harness, stale, fresh } = await recreate();
      const focused = document.activeElement;
      const stops = Array.from(harness.table.scrollContainer.querySelectorAll('[tabindex="0"]'));

      const result = call(stale, harness);

      expect(document.activeElement).toBe(focused);
      expect(Array.from(harness.table.scrollContainer.querySelectorAll('[tabindex="0"]'))).toEqual(stops);
      expect(result === undefined || result === null || result === false).toBe(true);
      fresh.destroy();
    });

    it('does not scroll on a destroyed table', async () => {
      const { harness, stale, fresh } = await recreate();
      const scroll = vi.spyOn(Element.prototype, 'scrollIntoView');

      stale.scrollControlIntoView(cell(harness.row('3'), 0));

      expect(scroll).not.toHaveBeenCalled();
      scroll.mockRestore();
      fresh.destroy();
    });

    it('leaves a pending focus request for the new table when the destroyed one is notified', async () => {
      const { harness, stale, fresh } = await recreate();
      const ifShouldFocus = vi.spyOn(harness.injector.get(WorkPackageViewFocusService), 'ifShouldFocus');

      stale.rowsChanged({ scope: 'all', rendered: true });

      expect(ifShouldFocus).not.toHaveBeenCalled();
      fresh.destroy();
    });

    it('does not collapse a group from a destroyed table', async () => {
      const { harness, stale, fresh } = await recreate(grouped);
      const collapsedGroups = harness.injector.get(WorkPackageViewCollapsedGroupsService);
      const header = harness.groupHeader(0);
      const identifier = header.dataset.groupIdentifier!;

      stale.navigateFrom(fresh.keyboardNavigation.positionOfCell(header)!, 'ArrowLeft');

      expect(collapsedGroups.config.state[identifier]).not.toBe(true);
      fresh.destroy();
    });
  });

  it('Tab from a control before the table lands on the first work package row', async () => {
    const table = await mount();
    const before = document.createElement('button');
    before.textContent = 'Before';
    table.table.tableAndTimelineContainer.before(before);
    try {
      before.focus();

      await userEvent.tab();

      expect(table.row('1')).toHaveFocus();
      expect(table.row('1')).toHaveAttribute('tabindex', '0');
      expect(navigation(table).position).toEqual({ key: wpOccurrenceKey('1'), cell: null, desiredColumn: null });
    } finally {
      before.remove();
    }
  });

  it('Tab from a row leaves the grid even when a late control is tabbable', async () => {
    const table = await mount();
    const late = document.createElement('span');
    late.setAttribute('tabindex', '0');
    table.row('1').querySelector(':scope > .wp-table--cell-td.subject')!.appendChild(late);
    table.row('1').focus();

    await userEvent.tab();

    expect(late).not.toHaveFocus();
    expect(insideGrid(table.table.scrollContainer, document.activeElement)).toBe(false);
  });

  it.each([
    ['header row', (table:TableHarness) => table.headerRow()],
    ['header cell', (table:TableHarness) => table.headerCells()[0]],
  ])('Tab from the %s leaves the table natively', async (_, origin) => {
    const table = await mount();
    origin(table).focus();

    expect(pressActive('Tab')).toBe(true);
    expect(origin(table)).toHaveFocus();
  });

  it('Shift+Tab from a row sweeps late controls too', async () => {
    const table = await mount();
    const late = document.createElement('span');
    late.setAttribute('tabindex', '0');
    table.row('2').querySelector(':scope > .wp-table--cell-td.subject')!.appendChild(late);
    table.row('2').focus();

    await userEvent.tab({ shift: true });

    expect(late).toHaveAttribute('tabindex', '-1');
    expect(late).not.toHaveFocus();
  });

  it('a refresh while the inline-create button has focus leaves it there', async () => {
    const table = await mount();
    table.row('1').focus();
    const button = within(table.container).getByRole('button', { name: 'Create new work package' });
    button.focus();

    table.table.refreshRows(resource(table, '2'));

    await waitFor(() => expect(button).toHaveFocus());
  });

  it('remembers a created row after render without moving Create focus', async () => {
    const table = await mount();
    const create = within(table.container).getByRole('button', { name: 'Create new work package' });
    create.focus();
    navigation(table).rememberWorkPackageAfterRender('2');

    const rendered = table.nextRender();
    table.table.redrawTable();
    await rendered;

    expect(create).toHaveFocus();
    expect(table.row('2')).toHaveAttribute('tabindex', '0');
    expect(table.row('2')).not.toHaveFocus();
    expect(navigation(table).position).toEqual({ key: wpOccurrenceKey('2'), cell: null, desiredColumn: null });
    await userEvent.tab({ shift: true });
    expect(table.row('2')).toHaveFocus();
  });

  it('discards a create remembrance after a newer user position', async () => {
    const table = await mount();
    const create = within(table.container).getByRole('button', { name: 'Create new work package' });
    navigation(table).rememberWorkPackageAfterRender('2');
    navigation(table).recordPosition({ key: wpOccurrenceKey('1'), cell: null, desiredColumn: null });
    table.row('1').focus();
    pressActive('ArrowDown');
    pressActive('ArrowDown');
    create.focus();

    const rendered = table.nextRender();
    table.table.redrawTable();
    await rendered;

    expect(create).toHaveFocus();
    expect(table.row('3')).toHaveAttribute('tabindex', '0');
    expect(table.row('2')).toHaveAttribute('tabindex', '-1');
    expect(navigation(table).position).toEqual({ key: wpOccurrenceKey('3'), cell: null, desiredColumn: null });
    await userEvent.tab({ shift: true });
    expect(table.row('3')).toHaveFocus();
  });

  it('takes the scroll container and its wrapper out of the Tab order', async () => {
    const table = await mount();
    expect(table.table.scrollContainer).toHaveAttribute('tabindex', '-1');
    expect(table.table.tableAndTimelineContainer).toHaveAttribute('tabindex', '-1');
  });

  it('ArrowDown/ArrowUp walk visible rows and reach the header and totals rows', async () => {
    const table = await mount();
    table.row('1').focus();

    expect(pressActive('ArrowUp')).toBe(false);
    expect(table.headerRow()).toHaveFocus();
    expect(table.headerRow()).toHaveAttribute('tabindex', '0');

    pressActive('ArrowDown');
    pressActive('ArrowDown');
    expect(table.row('2')).toHaveFocus();
    expect(table.row('1')).toHaveAttribute('tabindex', '-1');

    pressActive('ArrowDown');
    pressActive('ArrowDown');
    expect(table.totalsRow()).toHaveFocus();
  });

  it('ArrowRight enters the first cell, ArrowLeft on it returns to the row', async () => {
    const table = await mount();
    table.row('1').focus();

    pressActive('ArrowRight');
    expect(cell(table.row('1'), 0)).toHaveFocus();
    expect(navigation(table).position).toEqual({ key: wpOccurrenceKey('1'), cell: 0, desiredColumn: 0 });

    pressActive('ArrowLeft');
    expect(table.row('1')).toHaveFocus();
  });

  it('ArrowUp from a cell keeps the column across a one-cell group header', async () => {
    const table = await mount(grouped);
    cell(table.row('3'), 1).focus();

    pressActive('ArrowUp');
    expect(cell(table.groupHeader(1), 0)).toHaveFocus();

    pressActive('ArrowUp');
    expect(cell(table.row('2'), 1)).toHaveFocus();
  });

  it('ArrowRight on a collapsed hierarchy parent expands it without moving focus', async () => {
    const table = await mount({
      workPackages: [{ id: '1', children: [{ id: '2' }] }, { id: '2', ancestors: [{ id: '1' }] }],
      showHierarchies: true,
    });
    const hierarchies = table.injector.get(WorkPackageViewHierarchiesService);
    hierarchies.collapse('1');
    await waitFor(() => expect(table.row('2')).not.toBeVisible());
    table.row('1').focus();

    expect(pressActive('ArrowRight')).toBe(false);

    expect(hierarchies.collapsed('1')).toBe(false);
    await waitFor(() => expect(table.row('2')).toBeVisible());
    expect(table.row('1')).toHaveFocus();
  });

  it('announces hierarchy and relation states separately when either is collapsed', async () => {
    const table = await mount({
      workPackages: [{ id: '1' }, { id: '2', ancestors: [{ id: '1' }] }, { id: '3' }],
      showHierarchies: true,
      columns: ['id', 'subject', { id: 'follows', relationType: 'follows' }],
      relations: [{ from: '1', to: '3', type: 'follows', reverseType: 'precedes' }],
      translations: {
        'js.work_packages.table.expansion.hierarchy_collapsed': 'Hierarchy collapsed.',
        'js.work_packages.table.expansion.hierarchy_expanded': 'Hierarchy expanded.',
        'js.work_packages.table.expansion.relation_collapsed': '%{column} relations collapsed.',
        'js.work_packages.table.expansion.relation_expanded': '%{column} relations expanded.',
      },
    });
    const region = document.body.appendChild(document.createElement('live-region'));
    const announce = vi.spyOn(LiveRegionElement.prototype, 'announce');
    onTestFinished(() => {
      announce.mockRestore();
      region.remove();
    });
    const spoken = () => announce.mock.calls.map(([message]) => message);
    const toggle = () => within(table.row('1')).getByRole('button', { name: 'js.work_packages.table.relations_button' });
    const redraw = table.nextRender();
    fireEvent.click(toggle());
    await redraw;
    await waitFor(() => expect(spoken()).toEqual([
      'Hierarchy expanded. follows relations expanded.',
    ]));

    table.row('1').focus();
    pressActive('ArrowLeft');
    await waitFor(() => expect(spoken()).toEqual([
      'Hierarchy expanded. follows relations expanded.',
      'Hierarchy collapsed. follows relations expanded.',
    ]));

    pressActive('ArrowRight');
    await waitFor(() => expect(spoken()).toEqual([
      'Hierarchy expanded. follows relations expanded.',
      'Hierarchy collapsed. follows relations expanded.',
      'Hierarchy expanded. follows relations expanded.',
    ]));
    fireEvent.click(toggle());
    await waitFor(() => expect(spoken()).toEqual([
      'Hierarchy expanded. follows relations expanded.',
      'Hierarchy collapsed. follows relations expanded.',
      'Hierarchy expanded. follows relations expanded.',
      'Hierarchy expanded. follows relations collapsed.',
    ]));
  });

  it('reports no expansion for a hierarchy parent without a rendered indicator', async () => {
    const table = await mount({
      workPackages: [{ id: '1', children: [{ id: '2' }] }, { id: '2', ancestors: [{ id: '1' }] }],
      columns: ['id'],
      showHierarchies: true,
    });
    const hierarchies = table.injector.get(WorkPackageViewHierarchiesService);
    const occurrence = table.table.ledger.byKey(wpOccurrenceKey('1'))!;
    hierarchies.collapse('1');
    table.row('1').focus();

    expect(expansionStateOf(table.table, hierarchies, occurrence, 'workPackage')).toBeNull();
    expect(pressActive('ArrowRight')).toBe(false);
    expect(hierarchies.collapsed('1')).toBe(true);
    expect(cell(table.row('1'), 0)).toHaveFocus();
    expect(pressActive('ArrowLeft')).toBe(false);
    expect(table.row('1')).toHaveFocus();
    expect(hierarchies.collapsed('1')).toBe(true);
  });

  it('ArrowLeft on an expanded group header collapses it', async () => {
    const table = await mount(grouped);
    const collapsedGroups = table.injector.get(WorkPackageViewCollapsedGroupsService);
    const identifier = table.groupHeader(0).dataset.groupIdentifier!;
    table.groupHeader(0).focus();

    expect(pressActive('ArrowLeft')).toBe(false);

    expect(collapsedGroups.config.state[identifier]).toBe(true);
    await waitFor(() => expect(table.row('1')).not.toBeVisible());
    expect(table.groupHeader(0)).toHaveFocus();
  });

  it.each([
    { key: 'ArrowLeft', target: 'row', emptyGroupCollapsed: false },
    { key: 'ArrowRight', target: 'row', emptyGroupCollapsed: true },
    { key: 'Enter', target: 'row', emptyGroupCollapsed: false },
    { key: 'Enter', target: 'cell', emptyGroupCollapsed: true },
  ] as const)('$key on the $target of a group header without an identifier toggles no group', async ({ key, target, emptyGroupCollapsed }) => {
    const table = await mount(grouped);
    const collapsedGroups = table.injector.get(WorkPackageViewCollapsedGroupsService);
    collapsedGroups.update({ ...collapsedGroups.config, state: { '': emptyGroupCollapsed } });
    const header = table.groupHeader(0);
    Reflect.deleteProperty(table.table.ledger.byElement(header)!, 'groupIdentifier');
    const toggleGroupCollapseState = vi.spyOn(collapsedGroups, 'toggleGroupCollapseState');
    (target === 'cell' ? cell(header, 0) : header).focus();

    expect(pressActive(key)).toBe(false);

    expect(toggleGroupCollapseState).not.toHaveBeenCalled();
    expect(collapsedGroups.config.state['']).toBe(emptyGroupCollapsed);
  });

  it('Enter on a work package row replaces the selection with that row and anchors it', async () => {
    const table = await mount();
    const clicked:string[] = [];
    table.outputs.itemClicked.subscribe(({ workPackageId }) => clicked.push(workPackageId));
    table.click('1');
    table.click('3', { ctrlKey: true });
    table.row('2').focus();

    expect(pressActive('Enter')).toBe(false);

    expect(selectedIds(table)).toEqual(['2']);
    expect(table.focus.focusedWorkPackage).toBe('2');
    expect(clicked).toEqual(['1', '2']);
    table.click('3', { shiftKey: true });
    expect(selectedIds(table)).toEqual(['2', '3']);
  });

  it('Enter on a group header toggles its collapse', async () => {
    const table = await mount(grouped);
    const collapsedGroups = table.injector.get(WorkPackageViewCollapsedGroupsService);
    const identifier = table.groupHeader(0).dataset.groupIdentifier!;
    table.groupHeader(0).focus();

    expect(pressActive('Enter')).toBe(false);

    expect(collapsedGroups.config.state[identifier]).toBe(true);
    expect(selectedIds(table)).toEqual([]);
  });

  it('F2 on a work package row keeps the selection', async () => {
    const table = await mount();
    table.click('1');
    table.click('3', { ctrlKey: true });
    table.row('2').focus();

    expect(pressActive('F2')).toBe(true);

    expect(selectedIds(table)).toEqual(['1', '3']);
    expect(table.row('2')).toHaveFocus();
  });

  it('F2 on a group header leaves it expanded', async () => {
    const table = await mount(grouped);
    const collapsedGroups = table.injector.get(WorkPackageViewCollapsedGroupsService);
    const identifier = table.groupHeader(0).dataset.groupIdentifier!;
    table.groupHeader(0).focus();

    expect(pressActive('F2')).toBe(true);

    expect(collapsedGroups.config.state[identifier]).toBeFalsy();
  });

  it('Enter on a header cell clicks its menu button; on the configuration cell clicks the button', async () => {
    const table = await mount({ configuration: { columnMenuEnabled: true } });
    const [idHeader, , configurationHeader] = table.headerCells();
    const menuClicked = vi.fn();
    const buttonClicked = vi.fn();
    idHeader.querySelector('button')!.addEventListener('click', menuClicked);
    configurationHeader.querySelector('button')!.addEventListener('click', buttonClicked);

    idHeader.focus();
    expect(pressActive('Enter')).toBe(false);
    configurationHeader.focus();
    expect(pressActive('Enter')).toBe(false);

    expect(menuClicked).toHaveBeenCalledOnce();
    expect(buttonClicked).toHaveBeenCalledOnce();
  });

  it('Enter on a non-sortable column header still clicks its menu button', async () => {
    const table = await mount({ columns: ['id', { id: 'subject', sortable: false }] });
    const [, subjectHeader] = table.headerCells();
    const button = subjectHeader.querySelector('button')!;
    const clicked = vi.fn();
    button.addEventListener('click', clicked);

    subjectHeader.focus();
    expect(pressActive('Enter')).toBe(false);

    expect(clicked).toHaveBeenCalledOnce();
  });

  it('Enter on an editable cell opens its inline editor', async () => {
    const table = await mount({ editing: {} });
    const subjectCell = table.row('1').querySelector<HTMLTableCellElement>(':scope > .wp-table--cell-td.subject')!;
    subjectCell.focus();

    expect(pressActive('Enter')).toBe(false);

    await waitFor(() => expect(within(table.row('1')).getByRole('textbox')).toHaveFocus());
    expect(selectedIds(table)).toEqual([]);
  });

  it('Enter on a read-only cell does nothing', async () => {
    const table = await mount({ editing: {} });
    const idCell = table.row('1').querySelector<HTMLTableCellElement>(':scope > .wp-table--cell-td.id')!;
    idCell.focus();

    expect(pressActive('Enter')).toBe(true);

    expect(within(table.row('1')).queryByRole('textbox')).toBeNull();
    expect(table.table.editing.forms['1']).toBeUndefined();
    expect(idCell).toHaveFocus();
    expect(selectedIds(table)).toEqual([]);
  });

  it.each([
    ['Alt', 'ArrowDown', { altKey: true }],
    ['composition', 'ArrowDown', { isComposing: true }],
    ['Ctrl', 'ArrowDown', { ctrlKey: true }],
    ['Shift', 'PageDown', { shiftKey: true }],
    ['Shift', 'End', { shiftKey: true }],
  ])('keys with %s (%s) are not handled', async (_name, key, init) => {
    const table = await mount();
    table.row('2').focus();

    expect(pressActive(key, init)).toBe(true);

    expect(table.row('2')).toHaveFocus();
    expect(navigation(table).position?.key).toBe(wpOccurrenceKey('2'));
  });

  it('Shift+Enter on a work package row changes no selection', async () => {
    const table = await mount();
    table.click('1');
    table.row('2').focus();

    expect(pressActive('Enter', { shiftKey: true })).toBe(true);

    expect(selectedIds(table)).toEqual(['1']);
    expect(table.focus.focusedWorkPackage).toBe('1');
  });

  it('keys from inside an inner control are not handled', async () => {
    const table = await mount({}, (harness) => {
      harness.injector.get(DisplayFieldService).addFieldType(AnchorDisplayField, 'text', ['String']);
    });
    const subjectCell = table.row('1').querySelector<HTMLTableCellElement>(':scope > .wp-table--cell-td.subject')!;
    subjectCell.focus();
    const link = within(subjectCell).getByRole('link');

    expect(press(link, 'ArrowDown')).toBe(true);
    expect(press(link, 'Enter')).toBe(true);

    expect(navigation(table).position).toEqual({ key: wpOccurrenceKey('1'), cell: 1, desiredColumn: 1 });
    expect(subjectCell).toHaveFocus();
  });

  it('focus landing on a header sort link or a body inner control moves to its enclosing cell', async () => {
    const table = await mount({
      workPackages: [{ id: '1', children: [{ id: '2' }] }, { id: '2', ancestors: [{ id: '1' }] }],
      showHierarchies: true,
      columns: ['id', 'subject'],
    });
    const subjectHeader = table.headerCells()[1];

    focusFromOutside(within(subjectHeader).getByRole('button'));

    expect(subjectHeader).toHaveFocus();
    expect(subjectHeader).toHaveAttribute('tabindex', '0');
    expect(navigation(table).position).toEqual({ key: headerRowKey, cell: 1, desiredColumn: 1 });

    const toggle = table.row('1').querySelector<HTMLElement>('.wp-table--hierarchy-indicator')!;
    const toggleCell = toggle.closest<HTMLTableCellElement>('td, th')!;
    focusFromOutside(toggle);

    expect(toggleCell).toHaveFocus();
    expect(navigation(table).position).toEqual({
      key: wpOccurrenceKey('1'),
      cell: navigableCells(table.row('1')).indexOf(toggleCell),
      desiredColumn: navigableCells(table.row('1')).indexOf(toggleCell),
    });
  });

  it('focus moving onto an inner control adopts its cell without moving focus', async () => {
    const table = await mount({
      workPackages: [{ id: '1', children: [{ id: '2' }] }, { id: '2', ancestors: [{ id: '1' }] }],
      showHierarchies: true,
    });
    const toggle = table.row('1').querySelector<HTMLElement>('.wp-table--hierarchy-indicator')!;
    cell(table.row('2'), 0).focus();
    toggle.focus();

    expect(toggle).toHaveFocus();
    expect(navigation(table).position).toEqual(navigation(table).positionOfCell(toggle));
  });

  it.each(['row', 'cell'])('Tab into a control preserves its %s walk origin', async (entry) => {
    const table = await mount({ configuration: { actionsColumnEnabled: true } });
    const link = within(table.row('1')).getByRole('button', { name: 'js.label_open_context_menu' });
    const originElement = entry === 'row' ? table.row('1') : link.closest<HTMLElement>('td')!;
    originElement.focus();
    const origin = navigation(table).position;

    await userEvent.tab();

    expect(link).toHaveFocus();
    expect(navigation(table).position).toEqual(origin);
    expect(navigation(table).originForControl(link)).toEqual(origin);
  });

  it('focus from a pointer press on an inner control stays there until the press ends', async () => {
    const table = await mount({
      workPackages: [{ id: '1', children: [{ id: '2' }] }, { id: '2', ancestors: [{ id: '1' }] }],
      showHierarchies: true,
    });
    const toggle = table.row('1').querySelector<HTMLElement>('.wp-table--hierarchy-indicator')!;
    const toggleCell = toggle.closest<HTMLTableCellElement>('td, th')!;
    toggle.addEventListener('click', (event) => event.preventDefault());

    expect(fireEvent.mouseDown(toggle, { button: 0 })).toBe(true);
    toggle.focus();
    expect(toggle).toHaveFocus();

    fireEvent.mouseUp(toggle, { button: 0 });
    fireEvent.click(toggle);
    focusFromOutside(toggle);

    expect(toggleCell).toHaveFocus();
    expect(navigation(table).position).toEqual({
      key: wpOccurrenceKey('1'),
      cell: navigableCells(table.row('1')).indexOf(toggleCell),
      desiredColumn: navigableCells(table.row('1')).indexOf(toggleCell),
    });
  });

  it.each(['pointerUp', 'pointerCancel', 'dragEnd'] as const)('a pointer press ended by %s no longer holds back the redirect', async (end) => {
    const table = await mount({
      workPackages: [{ id: '1', children: [{ id: '2' }] }, { id: '2', ancestors: [{ id: '1' }] }],
      showHierarchies: true,
    });
    const toggle = table.row('1').querySelector<HTMLElement>('.wp-table--hierarchy-indicator')!;

    fireEvent.mouseDown(toggle, { button: 0 });
    fireEvent[end](toggle);
    toggle.focus();

    expect(toggle.closest<HTMLTableCellElement>('td, th')).toHaveFocus();
  });

  it('focus inside an open inline editor stays where the editor puts it', async () => {
    const table = await mount({ editing: {} });
    table.row('1').querySelector<HTMLTableCellElement>(':scope > .wp-table--cell-td.subject')!.focus();
    pressActive('Enter');
    const input = await waitFor(() => within(table.row('1')).getByRole('textbox'));
    const editorControl = document.createElement('span');
    editorControl.tabIndex = -1;
    input.after(editorControl);

    input.focus();
    expect(input).toHaveFocus();

    editorControl.focus();
    expect(editorControl).toHaveFocus();
  });

  it('Ctrl+End lands on the last sum, not on the empty menu cell after it', async () => {
    const table = await mount({
      columns: ['id', 'subject', 'estimatedTime'],
      totalSums: { estimatedTime: 3 },
      configuration: { columnMenuEnabled: true },
    });
    cell(table.row('1'), 0).focus();

    pressActive('End', { ctrlKey: true });

    expect(navigableCells(table.totalsRow())).toHaveLength(4);
    expect(cell(table.totalsRow(), 2)).toHaveFocus();
  });

  it('focus movement never changes selection, anchor or the focus service', async () => {
    const table = await mount({ totalSums: { subject: 3 } });
    table.click('2');
    table.row('1').focus();

    ['ArrowDown', 'ArrowDown', 'ArrowRight', 'ArrowUp', 'Home', 'End', 'ArrowLeft'].forEach((key) => pressActive(key));
    pressActive('Home', { ctrlKey: true });
    pressActive('End', { metaKey: true });

    expect(navigableCells(table.totalsRow()).at(-1)).toHaveFocus();
    expect(selectedIds(table)).toEqual(['2']);
    expect(table.focus.focusedWorkPackage).toBe('2');
    table.click('3', { shiftKey: true });
    expect(selectedIds(table)).toEqual(['2', '3']);
  });

  it('PageDown and PageUp move by the rows that fit below the sticky header, keeping one row in view', async () => {
    const table = await mount({ workPackages: ['1', '2', '3', '4', '5', '6'].map((id) => ({ id })) });
    const rowHeight = vi.spyOn(HTMLTableRowElement.prototype, 'getBoundingClientRect').mockReturnValue({ height: 20 } as DOMRect);
    Object.defineProperty(table.table.scrollContainer, 'clientHeight', { configurable: true, value: 80 });
    try {
      table.row('1').focus();

      expect(pressActive('PageDown')).toBe(false);
      expect(table.row('3')).toHaveFocus();
      expect(pressActive('PageUp')).toBe(false);
      expect(table.row('1')).toHaveFocus();
    } finally {
      rowHeight.mockRestore();
    }
  });

  it('PageDown and PageUp move at least one row when no more than one fits below the sticky header', async () => {
    const table = await mount({ workPackages: ['1', '2', '3'].map((id) => ({ id })) });
    const rowHeight = vi.spyOn(HTMLTableRowElement.prototype, 'getBoundingClientRect').mockReturnValue({ height: 20 } as DOMRect);
    Object.defineProperty(table.table.scrollContainer, 'clientHeight', { configurable: true, value: 30 });
    try {
      table.row('1').focus();

      pressActive('PageDown');
      expect(table.row('2')).toHaveFocus();
      pressActive('PageUp');
      expect(table.row('1')).toHaveFocus();
    } finally {
      rowHeight.mockRestore();
    }
  });

  it('keeps a row focused by PageDown clear of the sticky header', async () => {
    const table = await mount({ workPackages: ['1', '2', '3', '4', '5', '6'].map((id) => ({ id })) });
    const header = table.headerRow();
    const rowHeight = vi.spyOn(HTMLTableRowElement.prototype, 'getBoundingClientRect').mockImplementation(function (this:HTMLTableRowElement) {
      return { height: this === header ? 30 : 20 } as DOMRect;
    });
    Object.defineProperty(table.table.scrollContainer, 'clientHeight', { configurable: true, value: 90 });
    try {
      table.row('1').focus();

      pressActive('PageDown');

      expect(table.row('3')).toHaveFocus();
      expect(table.row('3').style.scrollMarginTop).toBe('30px');
    } finally {
      rowHeight.mockRestore();
    }
  });

  it('scrolls the table to the top when PageUp lands on the sticky header row', async () => {
    const table = await mount({ workPackages: ['1', '2', '3', '4', '5', '6'].map((id) => ({ id })) });
    const { scrollContainer } = table.table;
    scrollContainer.style.height = '60px';
    scrollContainer.style.overflow = 'auto';
    table.row('1').focus();
    scrollContainer.scrollTop = 40;
    expect(scrollContainer.scrollTop).toBe(40);

    pressActive('PageUp');

    expect(table.headerRow()).toHaveFocus();
    expect(scrollContainer.scrollTop).toBe(0);
  });

  describe('with the table scrolled down below its sticky header', () => {
    const mountScrolled = async () => {
      const table = await mount({
        workPackages: ['1', '2', '3', '4', '5', '6'].map((id) => ({ id })),
        configuration: { columnMenuEnabled: true },
      });
      const { scrollContainer } = table.table;
      scrollContainer.style.height = '60px';
      scrollContainer.style.overflow = 'auto';
      const thead = table.headerRow().parentElement!;
      thead.style.position = 'sticky';
      thead.style.top = '0';
      table.headerCells()[1].focus();
      scrollContainer.scrollTop = 40;
      expect(scrollContainer.scrollTop).toBe(40);
      return table;
    };

    it.each(['ArrowLeft', 'ArrowRight', 'Home', 'End'])('%s between header cells keeps the scroll position', async (key) => {
      const table = await mountScrolled();
      const origin = document.activeElement;

      pressActive(key);

      expect(document.activeElement).not.toBe(origin);
      expect(table.headerRow()).toContainElement(document.activeElement as HTMLElement);
      expect(table.table.scrollContainer.scrollTop).toBe(40);
    });

    it('returning focus from a column menu keeps the scroll position', async () => {
      const table = await mountScrolled();
      const header = table.headerCells()[1];
      header.querySelector('button')!.focus({ preventScroll: true });

      navigation(table).returnFocusFromMenu({ key: headerRowKey, cell: 1, desiredColumn: 1 });

      expect(header).toHaveFocus();
      expect(table.table.scrollContainer.scrollTop).toBe(40);
    });
  });

  it('PageDown with every group collapsed moves one group header', async () => {
    const table = await mount(grouped);
    const collapsedGroups = table.injector.get(WorkPackageViewCollapsedGroupsService);
    [0, 1].forEach((index) => collapsedGroups.toggleGroupCollapseState(table.groupHeader(index).dataset.groupIdentifier!));
    await waitFor(() => expect(table.row('3')).not.toBeVisible());
    table.groupHeader(0).focus();

    pressActive('PageDown');

    expect(table.groupHeader(1)).toHaveFocus();
  });

  it('leaves Enter on a group sums row to the browser', async () => {
    const table = await mount({
      ...grouped,
      groups: grouped.groups!.map((group) => ({ ...group, sums: { estimatedTime: 'PT1H' } as never })),
    });
    const collapsedGroups = table.injector.get(WorkPackageViewCollapsedGroupsService);
    const sumsRow = table.groupSums(0);
    sumsRow.focus();

    expect(press(sumsRow, 'Enter')).toBe(true);

    expect(selectedIds(table)).toEqual([]);
    expect(Object.values(collapsedGroups.config.state)).not.toContain(true);
    expect(sumsRow).toHaveFocus();
  });

  describe('on group sums rows with empty cells', () => {
    const mountWithSums = () => mount({
      ...groupedWithSums,
      columns: ['id', 'subject', 'status', 'estimatedTime'],
    });

    it('marks only the empty navigable cells as skipped', async () => {
      const table = await mountWithSums();

      expect(navigableCells(table.groupSums(0)).map((sumsCell) => sumsCell.hasAttribute(skippedCellAttribute)))
        .toEqual([false, true, true, false]);
    });

    it('ArrowDown lands on the nearest sum and keeps the column for the rows after it', async () => {
      const table = await mountWithSums();
      cell(table.row('2'), 1).focus();

      pressActive('ArrowDown');
      expect(cell(table.groupSums(0), 0)).toHaveFocus();

      pressActive('ArrowDown');
      pressActive('ArrowDown');
      expect(cell(table.row('3'), 1)).toHaveFocus();

      cell(table.row('2'), 2).focus();
      pressActive('ArrowDown');
      expect(cell(table.groupSums(0), 3)).toHaveFocus();
    });

    it('ArrowLeft and ArrowRight pass over the empty cells', async () => {
      const table = await mountWithSums();
      cell(table.groupSums(0), 0).focus();

      pressActive('ArrowRight');
      expect(cell(table.groupSums(0), 3)).toHaveFocus();

      pressActive('ArrowLeft');
      expect(cell(table.groupSums(0), 0)).toHaveFocus();
    });

    it('ArrowRight still leaves a clicked empty cell after Ctrl+A', async () => {
      const table = await mountWithSums();
      fireEvent.mouseDown(cell(table.groupSums(0), 1));
      cell(table.groupSums(0), 1).focus();
      expect(cell(table.groupSums(0), 1)).toHaveFocus();

      pressActive('a', { code: 'KeyA', ctrlKey: true });
      expect(selectedIds(table)).toEqual(['1', '2', '3']);
      pressActive('ArrowRight');

      expect(cell(table.groupSums(0), 3)).toHaveFocus();
    });
  });

  describe('on group sums rows without any sum shown', () => {
    const mountWithoutShownSums = () => mount({
      ...groupedWithSums,
      columns: ['id', 'subject', 'status'],
      configuration: { dragAndDropEnabled: true },
    });

    it('marks every navigable cell as skipped', async () => {
      const table = await mountWithoutShownSums();

      expect(navigableCells(table.groupSums(0)).map((sumsCell) => sumsCell.hasAttribute(skippedCellAttribute)))
        .toEqual([true, true, true]);
    });

    it('ArrowDown in cell focus passes over the row', async () => {
      const table = await mountWithoutShownSums();
      cell(table.row('2'), 1).focus();

      pressActive('ArrowDown');

      expect(cell(table.groupHeader(1), 0)).toHaveFocus();
    });

    it('ArrowUp and ArrowDown leave the row from a cell focused on it', async () => {
      const table = await mountWithoutShownSums();
      cell(table.groupSums(0), 1).focus();

      pressActive('ArrowUp');
      expect(cell(table.row('2'), 1)).toHaveFocus();

      cell(table.groupSums(0), 1).focus();
      pressActive('ArrowDown');
      expect(cell(table.groupHeader(1), 0)).toHaveFocus();
    });
  });

  it('adoptOverlay keeps the return path for an overlay that already holds focus', async () => {
    const table = await mount();
    const origin = { key: wpOccurrenceKey('1'), cell: null, desiredColumn: null };
    navigation(table).focusPosition(origin);
    const overlay = document.createElement('div');
    const button = document.createElement('button');
    overlay.append(button);
    document.body.append(overlay);
    try {
      button.focus();
      navigation(table).adoptOverlay(overlay);
      overlay.remove();

      expect(navigation(table).returnFocus(origin)).toBe(true);
      expect(table.row('1')).toHaveFocus();
    } finally {
      overlay.remove();
    }
  });

  it('returnFocus leaves focus on the scroll container itself', async () => {
    const table = await mount();
    const origin = { key: wpOccurrenceKey('2'), cell: null, desiredColumn: null };
    navigation(table).focusPosition(origin);
    const container = table.table.scrollContainer;
    container.focus();

    expect(navigation(table).returnFocus(origin)).toBe(false);
    expect(container).toHaveFocus();
  });

  it('returnFocus takes focus back from a row the table did not render', async () => {
    const table = await mount();
    const origin = { key: wpOccurrenceKey('2'), cell: null, desiredColumn: null };
    navigation(table).focusPosition(origin);
    const emptyBody = document.createElement('tbody');
    emptyBody.innerHTML = '<tr tabindex="-1"><td>No results</td></tr>';
    table.table.tbody.after(emptyBody);
    try {
      emptyBody.querySelector<HTMLTableRowElement>('tr')!.focus();

      expect(navigation(table).returnFocus(origin)).toBe(true);
      expect(table.row('2')).toHaveFocus();
    } finally {
      emptyBody.remove();
    }
  });

  it('repaintCurrentPosition before any focus keeps the first row as the Tab stop', async () => {
    const table = await mount();

    navigation(table).repaintCurrentPosition();

    expect(table.row('1')).toHaveAttribute('tabindex', '0');
    expect(table.row('2')).toHaveAttribute('tabindex', '-1');
  });

  it('focusPosition on an unrendered cell leaves focus and scroll alone', async () => {
    const table = await mount();
    const unrendered = { key: wpOccurrenceKey('1'), cell: 99, desiredColumn: 99 };
    table.row('1').focus();
    const scroll = vi.spyOn(Element.prototype, 'scrollIntoView');
    try {
      navigation(table).focusPosition(unrendered);

      expect(navigation(table).elementAt(unrendered)).toBeNull();
      expect(table.row('1')).toHaveFocus();
      expect(scroll).not.toHaveBeenCalled();
    } finally {
      scroll.mockRestore();
    }
  });

  it('returnFocus ignores a vanished origin and focus that left the table', async () => {
    const table = await mount();
    const origin = { key: wpOccurrenceKey('2'), cell: 1, desiredColumn: 1 };
    const outside = document.createElement('button');
    document.body.append(outside);
    try {
      cell(table.row('1'), 0).focus();
      outside.focus();
      outside.blur();

      navigation(table).returnFocus(origin);

      expect(document.body).toHaveFocus();
      outside.focus();
      navigation(table).returnFocus(origin);
      expect(outside).toHaveFocus();
      outside.remove();
      cell(table.row('1'), 0).focus();
      cell(table.row('1'), 0).blur();
      navigation(table).returnFocus({ key: wpOccurrenceKey('99'), cell: 1, desiredColumn: 1 });
      expect(cell(table.row('1'), 0)).toHaveFocus();
      navigation(table).returnFocus(origin);
      expect(cell(table.row('1'), 0)).toHaveFocus();
      navigation(table).recordPosition(origin);
      cell(table.row('1'), 0).blur();
      navigation(table).returnFocus(origin);
      expect(cell(table.row('2'), 1)).toHaveFocus();
    } finally {
      outside.remove();
    }
  });

  it('returnFocus leaves focus alone after it left the grid for the inline-create button', async () => {
    const table = await mount();
    const button = within(table.container).getByRole('button', { name: 'Create new work package' });
    button.focus();
    button.remove();

    navigation(table).returnFocus({ key: wpOccurrenceKey('2'), cell: 1, desiredColumn: 1 });

    expect(document.body).toHaveFocus();
  });

  it('returnFocus leaves focus in another open editor of the table', async () => {
    const table = await mount({ editing: {} });
    table.row('2').querySelector<HTMLTableCellElement>(':scope > .wp-table--cell-td.subject')!.focus();
    pressActive('Enter');
    const input = await waitFor(() => within(table.row('2')).getByRole('textbox'));
    await waitFor(() => expect(input).toHaveFocus());

    navigation(table).returnFocus({ key: wpOccurrenceKey('1'), cell: 1, desiredColumn: 1 });

    expect(input).toHaveFocus();
  });

  describe('header cell activation', () => {
    it('activates the header cell button with Enter', async () => {
      const table = await mount({ configuration: { columnMenuEnabled: true } });
      const th = table.headerCells()[1];
      const button = th.querySelector('button')!;
      const click = vi.fn();
      button.addEventListener('click', click);
      navigation(table).focusPosition({ key: headerRowKey, cell: 1, desiredColumn: 1 });

      pressActive('Enter');

      expect(click).toHaveBeenCalledTimes(1);
    });
  });

  describe('returnFocusFromMenu', () => {
    const origin = { key: wpOccurrenceKey('2'), cell: 1, desiredColumn: 1 };

    it('returns focus from a control inside the origin cell', async () => {
      const table = await mount();
      const control = document.createElement('button');
      cell(table.row('2'), 1).append(control);
      cell(table.row('2'), 1).focus();
      control.focus();
      expect(control).toHaveFocus();

      navigation(table).returnFocusFromMenu(origin);

      expect(cell(table.row('2'), 1)).toHaveFocus();
    });

    const visitMenu = (table:TableHarness) => {
      const menuItem = document.createElement('button');
      document.body.append(menuItem);
      cell(table.row('2'), 1).focus();
      menuItem.focus();
      return menuItem;
    };

    it('leaves focus on the scroll container the pointer moved to while the menu was open', async () => {
      const table = await mount();
      const menuItem = visitMenu(table);
      const container = table.table.scrollContainer;
      container.focus();
      menuItem.remove();

      navigation(table).returnFocusFromMenu(origin);

      expect(container).toHaveFocus();
    });

    it('focuses the origin again after focus visited the menu portal', async () => {
      const table = await mount();
      visitMenu(table).remove();

      navigation(table).returnFocus(origin);
      expect(document.body).toHaveFocus();

      navigation(table).returnFocusFromMenu(origin);
      expect(cell(table.row('2'), 1)).toHaveFocus();
    });

    it('restores the origin after a full render the menu action started', async () => {
      const table = await mount();
      const menuItem = visitMenu(table);
      const rendered = table.nextRender();
      table.table.redrawTable();
      menuItem.remove();

      navigation(table).returnFocusFromMenu(origin);
      await rendered;

      expect(cell(table.row('2'), 1)).toHaveFocus();
    });

    it('leaves focus on a control outside the table', async () => {
      const table = await mount();
      const menuItem = visitMenu(table);
      const input = document.createElement('input');
      document.body.append(input);
      try {
        menuItem.remove();
        input.focus();

        navigation(table).returnFocusFromMenu(origin);

        expect(input).toHaveFocus();
      } finally {
        input.remove();
      }
    });

    it('keeps focus outside the table for later returns when the user moved elsewhere meanwhile', async () => {
      const table = await mount();
      visitMenu(table).remove();
      const moved = { key: wpOccurrenceKey('3'), cell: 1, desiredColumn: 1 };
      navigation(table).recordPosition(moved);

      navigation(table).returnFocusFromMenu(origin);
      navigation(table).returnFocus(moved);

      expect(document.body).toHaveFocus();
    });

    it('does not restore an old menu origin after another cell received focus and blurred', async () => {
      const table = await mount();
      const menuItem = visitMenu(table);
      const newerCell = cell(table.row('3'), 1);
      newerCell.focus();
      newerCell.blur();
      menuItem.remove();

      navigation(table).returnFocusFromMenu(origin);

      expect(document.body).toHaveFocus();
      expect(navigation(table).position).toEqual(navigation(table).positionOfCell(newerCell));
    });

    it('returns to the recovered position when a render removed the origin row', async () => {
      const table = await mount();
      const menuItem = visitMenu(table);
      await table.render([{ id: '1' }, { id: '3' }]);
      menuItem.remove();
      expect(document.body).toHaveFocus();

      navigation(table).returnFocusFromMenu(origin);

      expect(navigation(table).position).toMatchObject({ key: wpOccurrenceKey('3') });
      expect(table.row('3')).toHaveFocus();
    });

    it('does nothing after the table is destroyed', async () => {
      const table = await mount();
      const keyboardNavigation = navigation(table);
      visitMenu(table).remove();
      await table.destroy();

      expect(() => keyboardNavigation.returnFocusFromMenu(origin)).not.toThrow();
      expect(document.body).toHaveFocus();
    });
  });

  it('consumes Home on the first cell without moving', async () => {
    const table = await mount();
    cell(table.row('1'), 0).focus();

    expect(pressActive('Home')).toBe(false);

    expect(cell(table.row('1'), 0)).toHaveFocus();
    expect(navigation(table).position).toEqual({ key: wpOccurrenceKey('1'), cell: 0, desiredColumn: 0 });
  });

  it('two tables on one page do not share positions', async () => {
    const states = new States();
    const first = await mount({ states });
    const second = await mount({ states });
    first.row('1').focus();

    pressActive('ArrowDown');

    expect(first.row('2')).toHaveFocus();
    expect(navigation(first).position?.key).toBe(wpOccurrenceKey('2'));
    expect(navigation(second).position).toBeNull();
    expect(second.row('1')).toHaveAttribute('tabindex', '0');
    expect(second.row('2')).toHaveAttribute('tabindex', '-1');
  });

  describe('pointer bookkeeping', () => {
    const cellIndex = (row:HTMLTableRowElement, selector:string) => navigableCells(row).indexOf(row.querySelector<HTMLTableCellElement>(selector)!);

    it('mousedown on a cell records that row and cell without moving DOM focus', async () => {
      const table = await mount();
      const subject = table.row('2').querySelector<HTMLTableCellElement>(':scope > .wp-table--cell-td.subject')!;

      fireEvent.mouseDown(subject, { button: 0 });

      expect(navigation(table).position).toEqual({ key: wpOccurrenceKey('2'), cell: 1, desiredColumn: 1 });
      expect(document.body).toHaveFocus();
      expect(cell(table.row('2'), 1)).toHaveAttribute('tabindex', '0');
      expect(table.row('1')).toHaveAttribute('tabindex', '-1');
    });

    it('mousedown on the row outside navigable cells records row focus', async () => {
      const table = await mount();

      fireEvent.mouseDown(table.row('3'), { button: 0 });

      expect(navigation(table).position).toEqual({ key: wpOccurrenceKey('3'), cell: null, desiredColumn: null });
      expect(document.body).toHaveFocus();
      expect(table.row('3')).toHaveAttribute('tabindex', '0');
    });

    it('mousedown on the ID link, hierarchy toggle, relation indicator and group header records the position', async () => {
      const table = await mount({
        workPackages: [{ id: '1', children: [{ id: '2' }] }, { id: '2', ancestors: [{ id: '1' }] }],
        showHierarchies: true,
        columns: ['id', 'subject', { id: 'relationsOfTypeFollows', relationType: 'follows' }],
        relations: [{ from: '1', to: '2', type: 'follows', reverseType: 'precedes' }],
        editing: { fields: ['id', 'subject'] },
      }, (harness) => {
        harness.injector.get(DisplayFieldService).addFieldType(AnchorDisplayField, 'text', ['String', 'Integer']);
      });
      const hierarchies = table.injector.get(WorkPackageViewHierarchiesService);
      const idCell = table.row('1').querySelector<HTMLTableCellElement>(':scope > .wp-table--cell-td.id')!;
      const link = within(idCell).getByRole('link');
      const toggle = table.row('1').querySelector<HTMLElement>('.wp-table--hierarchy-indicator')!;
      const relation = table.row('1').querySelector<HTMLElement>('td.relationsOfTypeFollows *')!;

      expect(fireEvent.mouseDown(link, { button: 0 })).toBe(true);
      expect(navigation(table).position).toEqual({ key: wpOccurrenceKey('1'), cell: cellIndex(table.row('1'), ':scope > .wp-table--cell-td.id'), desiredColumn: cellIndex(table.row('1'), ':scope > .wp-table--cell-td.id') });

      navigation(table).recordPosition({ key: wpOccurrenceKey('2'), cell: null, desiredColumn: null });
      const collapsedBefore = hierarchies.collapsed('1');
      fireEvent.mouseDown(toggle, { button: 0 });
      expect(navigation(table).position?.key).toBe(wpOccurrenceKey('1'));
      fireEvent.click(toggle);
      expect(hierarchies.collapsed('1')).toBe(!collapsedBefore);

      navigation(table).recordPosition({ key: wpOccurrenceKey('2'), cell: null, desiredColumn: null });
      fireEvent.mouseDown(relation, { button: 0 });
      expect(navigation(table).position).toEqual({
        key: wpOccurrenceKey('1'),
        cell: cellIndex(table.row('1'), 'td.relationsOfTypeFollows'),
        desiredColumn: cellIndex(table.row('1'), 'td.relationsOfTypeFollows'),
      });
    });

    it('closing the context menu opened by right-click on a display field returns focus to its cell', async () => {
      const table = await mount({ configuration: { contextMenuEnabled: true } });
      vi.spyOn(table.injector.get(WorkPackageContextMenuHelperService), 'getPermittedActions').mockReturnValue([]);
      let menu:OpActionMenuHost|undefined;
      vi.spyOn(table.injector.get(OpActionMenuService), 'show').mockImplementation((handler) => { menu = handler; });
      const subjectCell = table.row('1').querySelector<HTMLTableCellElement>(':scope > .wp-table--cell-td.subject')!;
      const field = subjectCell.querySelector<HTMLElement>('.inline-edit--display-field')!;

      fireEvent.mouseDown(field, { button: 2 });
      fireEvent.contextMenu(field);
      menu!.onClose(true);

      expect(subjectCell).toHaveFocus();
    });

    it('mousedown on a group header records the group position', async () => {
      const table = await mount(grouped);
      const header = table.groupHeader(1);

      fireEvent.mouseDown(header.querySelector('td, th') ?? header, { button: 0 });

      expect(navigation(table).position).toMatchObject({
        key: table.table.ledger.byElement(header)!.key,
        groupIdentifier: header.dataset.groupIdentifier,
      });
    });

    it('mousedown on the timeline side or the inline-create row changes nothing', async () => {
      const table = await mount({ timelineVisible: true });
      const before = { key: wpOccurrenceKey('1'), cell: 0, desiredColumn: 0 };
      navigation(table).recordPosition(before);
      const inlineCreate = table.addInlineCreateRow();

      fireEvent.mouseDown(table.timelineRow('2'), { button: 0 });
      fireEvent.mouseDown(inlineCreate.querySelector('td') ?? inlineCreate, { button: 0 });

      expect(navigation(table).position).toEqual(before);
    });
  });

  describe('recovery', () => {
    it('after a full re-render the same occurrence keeps focus', async () => {
      const table = await mount();
      cell(table.row('2'), 1).focus();

      await table.render([{ id: '3' }, { id: '2' }, { id: '1' }]);

      expect(cell(table.row('2'), 1)).toHaveFocus();
      expect(navigation(table).position).toEqual({ key: wpOccurrenceKey('2'), cell: 1, desiredColumn: 1 });
    });

    it('after a re-render that removed the focused row, the nearest visible row gets focus', async () => {
      const table = await mount();
      table.row('2').focus();

      await table.render([{ id: '1' }, { id: '3' }]);

      expect(table.row('3')).toHaveFocus();
      expect(navigation(table).position).toEqual({ key: wpOccurrenceKey('3'), cell: null, desiredColumn: null });
    });

    it('moves an unentered Tab stop off a row hidden by a collapse', async () => {
      const table = await mount();
      expect(table.row('1')).toHaveAttribute('tabindex', '0');

      table.table.setHidden(new Map([[wpOccurrenceKey('1'), true]]));

      expect(table.row('1')).toHaveAttribute('tabindex', '-1');
      expect(table.row('2')).toHaveAttribute('tabindex', '0');
    });

    it('initializes the Tab stop on the first work package after an empty table fills', async () => {
      const table = await mount({ workPackages: [] });
      expect(table.headerRow()).toHaveAttribute('tabindex', '0');

      await table.render([{ id: '1' }, { id: '2' }]);

      expect(table.row('1')).toHaveAttribute('tabindex', '0');
      expect(table.headerRow()).toHaveAttribute('tabindex', '-1');
    });

    it('returns to the origin when a full render retires an editor focused in its overlay', async () => {
      const table = await mount({ editing: {} });
      cell(table.row('2'), 1).focus();
      pressActive('Enter');
      await waitFor(() => expect(table.table.editing.forms['2'].activeFields.subject).toBeDefined());
      const handler = table.table.editing.forms['2'].activeFields.subject;
      const overlay = document.body.appendChild(document.createElement('button'));
      handler.registerOverlay(overlay);
      handler.onDestroy.subscribe(() => overlay.remove());
      overlay.focus();

      await table.render();

      expect(overlay).not.toBeInTheDocument();
      expect(cell(table.row('2'), 1)).toHaveFocus();
    });

    it('repaints Tab stops only within the rows a keyed mutation names and the stop', async () => {
      const table = await mount();
      const stop = table.row('1');
      expect(stop).toHaveAttribute('tabindex', '0');
      const observer = new MutationObserver(() => undefined);
      observer.observe(table.table.scrollContainer, { attributes: true, attributeFilter: ['tabindex'], subtree: true });

      table.table.mutateWorkPackages(['3'], () => undefined);

      const touched = observer.takeRecords().map((record) => record.target as HTMLElement);
      observer.disconnect();
      expect(touched.filter((element) => !table.row('3').contains(element) && !stop.contains(element))).toEqual([]);
      expect(stop).toHaveAttribute('tabindex', '0');
    });

    it('repaints Tab stops only within the changed rows while focus rests on another row', async () => {
      const table = await mount();
      table.row('2').focus();
      const observer = new MutationObserver(() => undefined);
      observer.observe(table.table.scrollContainer, { attributes: true, attributeFilter: ['tabindex'], subtree: true });

      table.table.mutateWorkPackages(['3'], () => undefined);

      const touched = observer.takeRecords().map((record) => record.target as HTMLElement);
      observer.disconnect();
      expect(touched.filter((element) => !table.row('3').contains(element) && !table.row('2').contains(element))).toEqual([]);
      expect(table.row('2')).toHaveFocus();
      expect(table.row('2')).toHaveAttribute('tabindex', '0');
    });

    it('leaves focus on the scroll container itself when a mutation settles', async () => {
      const table = await mount();
      table.row('2').focus();
      const container = table.table.scrollContainer;
      container.focus();

      table.table.mutate('all', () => undefined);

      expect(container).toHaveFocus();
    });

    it('leaves focus on the scroll container when a render pending since a row held focus commits', async () => {
      const table = await mount();
      const frames = table.holdFrames();
      try {
        table.row('2').focus();
        table.table.redrawTable();
        const container = table.table.scrollContainer;
        container.focus();

        frames.commit();

        expect(container).toHaveFocus();
      } finally {
        frames.release();
      }
    });

    it('a re-render while focus is in another table does not steal focus', async () => {
      const states = new States();
      const first = await mount({ states });
      const second = await mount({ states });
      first.row('2').focus();
      second.row('1').focus();

      await first.render();

      expect(second.row('1')).toHaveFocus();
      expect(navigation(first).position?.key).toBe(wpOccurrenceKey('2'));
      expect(first.row('2')).toHaveAttribute('tabindex', '0');
    });

    it('a row refresh re-focuses the replaced cell at the same column', async () => {
      const table = await mount();
      const replaced = cell(table.row('2'), 1);
      replaced.focus();

      table.table.refreshRows(resource(table, '2'));

      expect(replaced).not.toBeInTheDocument();
      expect(cell(table.row('2'), 1)).toHaveFocus();
      expect(navigation(table).position).toEqual({ key: wpOccurrenceKey('2'), cell: 1, desiredColumn: 1 });
    });

    it('ifShouldFocus wins over the remembered position and becomes it', async () => {
      const table = await mount();
      const focusHelper = vi.spyOn(table.injector.get(FocusHelperService), 'focus');
      cell(table.row('1'), 1).focus();

      table.focus.updateFocus('3', true);
      await table.render();

      expect(table.row('3')).toHaveFocus();
      expect(navigation(table).position).toEqual({ key: wpOccurrenceKey('3'), cell: null, desiredColumn: null });
      expect(focusHelper).not.toHaveBeenCalled();
    });

    it('a group header position survives an earlier group disappearing', async () => {
      const table = await mount(grouped);
      const identifier = table.groupHeader(1).dataset.groupIdentifier;
      table.groupHeader(1).focus();

      table.querySpace.groups.putValue([buildGroup({ value: 'In progress', href: inProgressStatus.href, count: 1 }, 'status', 0)]);
      await table.render([{ id: '3', attributes: { status: inProgressStatus } }]);

      expect(table.groupHeader(0)).toHaveFocus();
      expect(table.groupHeader(0).dataset.groupIdentifier).toBe(identifier);
      expect(navigation(table).position).toMatchObject({ key: table.table.ledger.byElement(table.groupHeader(0))!.key, groupIdentifier: identifier });
    });

    it('a group header position is dropped when groupBy changes', async () => {
      const table = await mount(grouped);
      table.groupHeader(1).focus();
      const bug = { href: '/api/v3/types/1' };
      const task = { href: '/api/v3/types/2' };

      table.querySpace.query.putValue(buildQuery(['id', 'subject'], 'type', false, false));
      table.querySpace.groups.putValue([
        buildGroup({ value: 'Bug', href: bug.href, count: 1 }, 'type', 0),
        buildGroup({ value: 'Task', href: task.href, count: 2 }, 'type', 1),
      ]);
      await table.render([
        { id: '1', attributes: { type: bug } },
        { id: '2', attributes: { type: task } },
        { id: '3', attributes: { type: task } },
      ]);

      expect(table.row('2')).toHaveFocus();
      expect(navigation(table).position).toEqual({ key: wpOccurrenceKey('2'), cell: null, desiredColumn: null });
    });

    it('collapsing the focused row\'s parent moves focus to the parent', async () => {
      const table = await mount({
        workPackages: [
          { id: '1', children: [{ id: '2' }, { id: '3' }] },
          { id: '2', ancestors: [{ id: '1' }] },
          { id: '3', ancestors: [{ id: '1' }] },
          { id: '4' },
        ],
        showHierarchies: true,
      });
      table.row('3').focus();

      table.injector.get(WorkPackageViewHierarchiesService).collapse('1');

      await waitFor(() => expect(table.row('3')).not.toBeVisible());
      expect(table.row('1')).toHaveFocus();
      expect(navigation(table).position).toEqual({ key: wpOccurrenceKey('1'), cell: null, desiredColumn: null });
    });

    it('returns a menu to the parent a collapse moved focus to', async () => {
      const table = await mount({
        workPackages: [
          { id: '1', children: [{ id: '2' }, { id: '3' }] },
          { id: '2', ancestors: [{ id: '1' }] },
          { id: '3', ancestors: [{ id: '1' }] },
          { id: '4' },
        ],
        showHierarchies: true,
      });
      table.row('3').focus();
      table.injector.get(WorkPackageViewHierarchiesService).collapse('1');
      await waitFor(() => expect(table.row('1')).toHaveFocus());
      const menuItem = document.createElement('button');
      document.body.append(menuItem);
      menuItem.focus();
      menuItem.remove();
      expect(document.body).toHaveFocus();

      navigation(table).returnFocusFromMenu({ key: wpOccurrenceKey('1'), cell: null, desiredColumn: null });

      expect(table.row('1')).toHaveFocus();
    });

    it('focuses a created row after render when focus had returned to the grid', async () => {
      const table = await mount();
      table.row('1').focus();
      const create = within(table.container).getByRole('button', { name: 'Create new work package' });
      create.focus();
      navigation(table).rememberWorkPackageAfterRender('2');
      await userEvent.tab({ shift: true });
      expect(table.row('1')).toHaveFocus();

      const rendered = table.nextRender();
      table.table.redrawTable();
      await rendered;

      expect(table.row('2')).toHaveFocus();
      expect(navigation(table).position).toEqual({ key: wpOccurrenceKey('2'), cell: null, desiredColumn: null });
    });

    it('filtering to zero rows moves focus to the header row', async () => {
      const table = await mount();
      cell(table.row('2'), 1).focus();

      await table.render([]);

      expect(table.headerRow()).toHaveFocus();
      expect(navigation(table).position).toEqual({ key: 'header', cell: null, desiredColumn: null });
    });

    it('does not restore after a render when focus left the grid and the outside control went away', async () => {
      const table = await mount();
      const outside = document.createElement('button');
      document.body.append(outside);
      try {
        table.row('1').focus();
        table.table.mutate('positions', () => {
          outside.focus();
          outside.remove();
          table.table.refreshRows(resource(table, '1'));
        });

        expect(document.body).toHaveFocus();
        expect(table.row('1')).toHaveAttribute('tabindex', '0');
      } finally {
        outside.remove();
      }
    });

    it('leaves focus on a still-connected inner control when another row refreshes', async () => {
      const table = await mount({}, (harness) => {
        harness.injector.get(DisplayFieldService).addFieldType(AnchorDisplayField, 'text', ['String']);
      });
      const subjectCell = table.row('1').querySelector<HTMLTableCellElement>(':scope > .wp-table--cell-td.subject')!;
      const link = within(subjectCell).getByRole('link');
      fireEvent.mouseDown(link, { button: 0 });
      link.focus();

      table.table.refreshRows(resource(table, '2'));

      expect(link).toHaveFocus();
      expect(subjectCell).toHaveAttribute('tabindex', '0');
      fireEvent.mouseUp(link, { button: 0 });
    });

    it('restores to the hiding parent when focus sits on a row a collapse hid without moving focus', async () => {
      const table = await mount({
        workPackages: [{ id: '1', children: [{ id: '2' }] }, { id: '2', ancestors: [{ id: '1' }] }, { id: '3' }],
        showHierarchies: true,
      });
      cell(table.row('2'), 1).focus();

      table.injector.get(WorkPackageViewHierarchiesService).collapse('1');

      await waitFor(() => expect(table.row('2')).not.toBeVisible());
      expect(table.row('1')).toHaveFocus();
      expect(navigation(table).position).toEqual({ key: wpOccurrenceKey('1'), cell: null, desiredColumn: null });
    });

    it('moves focus off a row the ledger hides while it stays focused and visible', async () => {
      const table = await mount();
      table.row('2').focus();

      table.table.setHidden(new Map([[wpOccurrenceKey('2'), true]]));

      expect(table.row('2')).toBeVisible();
      expect(table.row('1')).toHaveFocus();
      expect(navigation(table).position).toEqual({ key: wpOccurrenceKey('1'), cell: null, desiredColumn: null });
    });

    it('publishes a render when the collapse hides no stamped rows', async () => {
      const table = await mount(grouped);
      table.rows().forEach((row) => { delete row.dataset.occurrenceKey; });
      const header = table.groupHeader(0);
      header.focus();

      table.table.setGroupsCollapseState({ [header.dataset.groupIdentifier!]: true });

      expect(table.groupHeader(0)).not.toBe(header);
      expect(table.groupHeader(0)).toHaveFocus();
    });

    it('reaches the totals row after the sums row renders late', async () => {
      const table = await mount();
      const totals = table.totalsRow();
      const cells = totals.innerHTML;
      totals.innerHTML = '';
      await table.render();
      cell(table.row('3'), 0).focus();

      table.table.mutate(new Set([totalsRowKey]), () => { totals.innerHTML = cells; });

      expect(navigableCells(totals).every((totalsCell) => totalsCell.getAttribute('tabindex') === '-1')).toBe(true);
      expect(pressActive('ArrowDown')).toBe(false);
      expect(navigableCells(totals)[0]).toHaveFocus();
    });

    it('keeps focus on the totals row across a sums refresh', async () => {
      const table = await mount({ totalSums: { subject: 3 } });
      const totals = table.totalsRow();
      navigableCells(totals)[1].focus();

      table.table.mutate(new Set([totalsRowKey]), () => {
        totals.innerHTML = totals.innerHTML.replaceAll(/ tabindex="[^"]*"/g, '');
      });

      expect(navigableCells(totals)[1]).toHaveFocus();
      expect(navigation(table).position).toEqual({ key: totalsRowKey, cell: 1, desiredColumn: 1 });
    });

    it('keeps ownership captured during a pending render when a second capture sees body', async () => {
      const table = await mount();
      const frames = table.holdFrames();
      try {
        table.row('2').focus();
        table.table.redrawTableAndTimeline();
        await Promise.resolve();
        table.row('2').blur();
        table.table.mutate('positions', () => undefined);

        frames.commit();

        expect(table.row('2')).toHaveFocus();
      } finally {
        frames.release();
      }
    });

    it('a row refresh between scheduling a full render and its commit leaves focus to the commit', async () => {
      const table = await mount();
      const frames = table.holdFrames();
      try {
        table.row('2').focus();
        table.table.redrawTableAndTimeline();
        await Promise.resolve();
        table.table.refreshRows(resource(table, '2'));
        const refreshed = table.row('2');

        frames.commit();

        expect(table.row('2')).not.toBe(refreshed);
        expect(table.row('2')).toHaveFocus();
      } finally {
        frames.release();
      }
    });

    it('a table destroyed before the rAF commit restores nothing and throws nothing', async () => {
      const table = await mount();
      const frames = table.holdFrames();
      try {
        table.row('2').focus();
        table.table.redrawTableAndTimeline();
        table.table.destroy();
        table.row('2').blur();

        expect(() => frames.commit()).not.toThrow();
        table.querySpace.tableRendered.putValue(table.querySpace.tableRendered.value);

        expect(document.body).toHaveFocus();
      } finally {
        frames.release();
      }
    });
  });

  describe('selection chords', () => {
    it('fire only on the roving stop', async () => {
      const table = await mount({}, (harness) => {
        harness.injector.get(DisplayFieldService).addFieldType(AnchorDisplayField, 'text', ['String']);
      });
      const subjectCell = table.row('1').querySelector<HTMLTableCellElement>(':scope > .wp-table--cell-td.subject')!;
      subjectCell.focus();
      const link = within(subjectCell).getByRole('link');

      expect(press(link, ' ', { shiftKey: true })).toBe(true);
      expect(press(link, 'ArrowDown', { shiftKey: true })).toBe(true);

      expect(selectedIds(table)).toEqual([]);
      expect(subjectCell).toHaveFocus();
    });

    it('leave Shift+ArrowLeft and Shift+ArrowRight unconsumed and in place', async () => {
      const table = await mount();
      table.row('1').focus();

      expect(pressActive('ArrowRight', { shiftKey: true })).toBe(true);
      expect(pressActive('ArrowLeft', { shiftKey: true })).toBe(true);

      expect(table.row('1')).toHaveFocus();
      expect(navigation(table).position).toEqual({ key: wpOccurrenceKey('1'), cell: null, desiredColumn: null });
    });

    it('leave Tab handling unchanged with Shift held', async () => {
      const table = await mount();
      table.row('2').focus();

      expect(pressActive('Tab', { shiftKey: true })).toBe(true);

      expect(table.row('2')).toHaveAttribute('tabindex', '0');
      expect(selectedIds(table)).toEqual([]);
    });

    it('handle Ctrl+A once', async () => {
      const table = await mount();
      const selectAll = vi.spyOn(table.selection, 'selectAll');
      table.row('1').focus();

      expect(pressActive('a', { code: 'KeyA', ctrlKey: true })).toBe(false);

      expect(selectAll).toHaveBeenCalledTimes(1);
      expect(selectedIds(table)).toEqual(['1', '2', '3']);
    });

    it.each([
      ['Ctrl+D', { code: 'KeyD', ctrlKey: true }],
      ['Meta+D', { code: 'KeyD', metaKey: true }],
    ])('leave %s to the browser', async (_chord, init) => {
      const table = await mount();
      table.row('1').focus();
      expect(pressActive(' ', { shiftKey: true })).toBe(false);
      expect(selectedIds(table)).toEqual(['1']);

      expect(pressActive('d', init)).toBe(true);

      expect(selectedIds(table)).toEqual(['1']);
      expect(table.row('1')).toHaveFocus();
    });
  });

  describe.each<ConsumerName>(['search', 'macro', 'widget', 'queryGroup', 'bcf'])('the %s consumer', (name) => {
    const mountConsumer = (options:Partial<TableHarnessOptions> = {}) => mount({
      ...options,
      configuration: { ...consumerConfiguration(name), ...options.configuration },
    });

    it('renders as many header cells as data cells', async () => {
      const table = await mountConsumer();

      expect(table.headerCells()).toHaveLength(table.row('1').cells.length);
    });

    it('leaves the first row as the only Tab stop', async () => {
      const table = await mountConsumer();

      expect(Array.from(table.container.querySelectorAll('[tabindex="0"]'))).toEqual([table.row('1')]);
    });

    it('marks exactly the cells isNavigableColumn names', async () => {
      const table = await mountConsumer();
      const configuration = new WorkPackageTableConfiguration(consumerConfiguration(name));
      const columns = [
        ...(configuration.dragAndDropEnabled ? [internalSortColumn] : []),
        { id: 'id' } as QueryColumn,
        { id: 'subject' } as QueryColumn,
        internalContextMenuColumn,
      ];

      expect(navigableCells(table.row('1'))).toHaveLength(columns.filter((column) => isNavigableColumn(column, configuration)).length);
    });

    it.each([
      ['Shift+F10', { key: 'F10', shiftKey: true }],
      ['Menu', { key: 'ContextMenu' }],
    ])('opens the context menu on %s only for the BCF list', async (_chord, init) => {
      const table = await mountConsumer();
      vi.spyOn(table.injector.get(WorkPackageContextMenuHelperService), 'getPermittedActions').mockReturnValue([]);
      const show = vi.spyOn(table.injector.get(OpActionMenuService), 'show').mockImplementation(() => undefined);
      table.row('1').focus();

      fireEvent.keyDown(table.row('1'), init);

      expect(show).toHaveBeenCalledTimes(name === 'bcf' ? 1 : 0);
    });

    it('selects the focused row on Shift+Space', async () => {
      const table = await mountConsumer();
      table.row('2').focus();

      expect(pressActive(' ', { shiftKey: true })).toBe(false);

      expect(selectedIds(table)).toEqual(['2']);
    });
  });

  describe('two consumer tables on one page', () => {
    const mountPair = async (options:Partial<TableHarnessOptions> = {}) => {
      const states = new States();
      const first = await mount({ states, configuration: consumerConfiguration('bcf'), ...options });
      const second = await mount({ states, configuration: consumerConfiguration('bcf'), ...options });
      return [first, second] as const;
    };

    const tabindexes = (table:TableHarness) => Array.from(table.container.querySelectorAll('[tabindex]'))
      .map((element) => [element, element.getAttribute('tabindex')]);

    it('a re-render of one leaves the roving tabindex of the other unchanged', async () => {
      const [first, second] = await mountPair();
      const before = tabindexes(second);
      first.row('2').focus();

      await first.render();
      first.table.refreshRows(resource(first, '1'));

      expect(before.length).toBeGreaterThan(0);
      expect(tabindexes(second)).toEqual(before);
    });

    it('a re-render of one leaves an active create input of the other focused', async () => {
      const [first, second] = await mountPair();
      first.row('2').focus();
      expect(navigation(first).position?.key).toBe(wpOccurrenceKey('2'));
      const input = document.createElement('input');
      second.addInlineCreateRow().cells[0].append(input);
      input.focus();

      await first.render();

      expect(input).toHaveFocus();
      expect(navigation(first).position?.key).toBe(wpOccurrenceKey('2'));
    });

    it('closing a menu with Escape keeps the other selection until a plain Escape clears both', async () => {
      const [first, second] = await mountPair();
      const page = document.createElement('div');
      page.id = 'wrapper';
      document.body.append(page);
      vi.spyOn(first.injector.get(WorkPackageContextMenuHelperService), 'getPermittedActions')
        .mockReturnValue([{ key: 'test-action', text: 'Test action', link: '#' }]);
      try {
        first.click('1');
        second.click('2');
        first.row('1').focus();
        fireEvent.keyDown(first.row('1'), { key: 'F10', shiftKey: true });
        await waitFor(() => expect(document.querySelector('op-action-menu [role="menuitem"]')).toHaveFocus());

        fireEvent.keyDown(document.activeElement!, { key: 'Escape' });
        await waitFor(() => expect(document.querySelector('op-action-menu [role="menuitem"]')).toBeNull());

        expect(selectedIds(first)).toEqual(['1']);
        expect(selectedIds(second)).toEqual(['2']);

        fireEvent.keyDown(document.body, { key: 'Escape' });

        expect(selectedIds(first)).toEqual([]);
        expect(selectedIds(second)).toEqual([]);
      } finally {
        first.injector.get(OpActionMenuService).close();
        page.remove();
      }
    });

    it('Ctrl+A with focus in one table selects only that table', async () => {
      const [first, second] = await mountPair();
      second.row('1').focus();

      expect(pressActive('a', { code: 'KeyA', ctrlKey: true })).toBe(false);

      expect(selectedIds(second)).toEqual(['1', '2', '3']);
      expect(selectedIds(first)).toEqual([]);
    });
  });

  describe('a query group beside the main list', () => {
    const mountListAndGroup = async (options:Partial<TableHarnessOptions> = {}) => {
      const states = new States();
      const list = await mount({ states, configuration: consumerConfiguration('list') });
      const group = await mount({
        states,
        workPackages: [{ id: '4' }, { id: '5' }],
        ...options,
        configuration: consumerConfiguration('queryGroup'),
      });
      return [list, group] as const;
    };

    const openEditor = async (table:TableHarness, id:string, fieldName:string) => {
      const target = table.row(id).querySelector<HTMLElement>(`:scope > .wp-table--cell-td.${fieldName}`)!;
      navigation(table).focusPosition(navigation(table).positionOfCell(target)!);
      fireEvent.keyDown(target, { key: 'Enter' });
      await waitFor(() => expect(within(target).getByRole('textbox')).toHaveFocus());
      return { cell: target, handler: table.table.editing.forms[id].activeFields[fieldName] };
    };

    const openDatePicker = (table:TableHarness, handler:EditFieldHandler) => {
      const overlay = document.body.appendChild(document.createElement('div'));
      overlay.className = 'spot-modal-overlay spot-modal-overlay_active';
      overlay.setAttribute('role', 'dialog');
      const element = overlay.appendChild(document.createElement('div'));
      const apply = element.appendChild(document.createElement('button'));
      apply.textContent = 'Save';
      const modal = { closingEvent: new Subject<void>(), element, closeMe: vi.fn() };
      const injector = Injector.create({
        parent: table.injector,
        providers: [
          { provide: OpEditingPortalHandlerToken, useValue: handler },
          {
            provide: OpEditingPortalChangesetToken,
            useValue: {
              projectedResource: resource(table, '4'),
              schema: { ofProperty: () => ({}), mappedName: (name:string) => name, isMilestone: false },
              state: null,
            },
          },
          { provide: OpEditingPortalSchemaToken, useValue: {} },
          { provide: ElementRef, useValue: new ElementRef(handler.element) },
          { provide: ChangeDetectorRef, useValue: { markForCheck: () => undefined, detectChanges: () => undefined } },
          { provide: OpModalService, useValue: { show: () => of(modal), activeModalInstance$: new BehaviorSubject<unknown>(null) } },
          { provide: TimezoneService, useValue: {} },
          { provide: DeviceService, useValue: {} },
        ],
      });
      const field = runInInjectionContext(injector, () => new TableDateField());
      field.showDatePickerModal();
      apply.focus();
      return { overlay, apply, close: () => modal.closingEvent.next() };
    };

    it('keeps a date editor overlay of the group owned by the group while the list re-renders and sees Escape', async () => {
      const [list, group] = await mountListAndGroup({
        columns: ['id', 'subject', 'startDate'],
        editing: { fields: ['startDate', 'combinedDate'] },
      });
      const { handler } = await openEditor(group, '4', 'startDate');
      const { overlay, apply, close } = openDatePicker(group, handler);
      try {
        expect(apply).toHaveFocus();
        expect(group.table.editing.owns(overlay)).toBe(true);
        expect(list.table.editing.owns(overlay)).toBe(false);

        await list.render();
        fireEvent.keyDown(apply, { key: 'Escape' });

        expect(apply).toHaveFocus();
        expect(overlay).toBeInTheDocument();
        expect(group.table.editing.forms['4'].activeFields.startDate).toBe(handler);
        expect(group.table.editing.owns(overlay)).toBe(true);

        close();

        expect(group.table.editing.forms['4'].activeFields.startDate).toBeUndefined();
        expect(group.row('4').querySelector('td.startDate')).toHaveFocus();
      } finally {
        overlay.remove();
      }
    });

    it('leaves focus in the list when a pending save of the group completes', async () => {
      let resolveSave!:(value:{ resource:WorkPackageResource; wasNew:boolean }) => void;
      const [list, group] = await mountListAndGroup({
        editing: { save: () => new Promise((resolve) => { resolveSave = resolve; }) },
      });
      const { cell, handler } = await openEditor(group, '4', 'subject');
      const submission = handler.handleUserSubmit();
      await waitFor(() => expect(resolveSave).toBeDefined());

      list.row('2').focus();
      const saved = buildWorkPackage({ id: '4', subject: 'Changed' });
      group.injector.get(States).workPackages.get('4').putValue(saved);
      resolveSave({ resource: saved, wasNew: false });
      await submission;

      expect(list.row('2')).toHaveFocus();
      expect(cell).not.toHaveFocus();
    });
  });
});
