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

import { CommonModule } from '@angular/common';
import { ChangeDetectionStrategy, Component, Input } from '@angular/core';
import { TestBed } from '@angular/core/testing';
import { FormsModule } from '@angular/forms';
import { ContentLoaderModule } from '@ngneat/content-loader';
import { fireEvent, within } from '@testing-library/dom';
import { BehaviorSubject, EMPTY, of, Subject } from 'rxjs';
import { ApiV3Service } from 'core-app/core/apiv3/api-v3.service';
import { CurrentProjectService } from 'core-app/core/current-project/current-project.service';
import { I18nService } from 'core-app/core/i18n/i18n.service';
import { ActionsService } from 'core-app/core/state/actions/actions.service';
import { OpWorkPackagesCalendarService } from 'core-app/features/calendar/op-work-packages-calendar.service';
import { WorkPackageResource } from 'core-app/features/hal/resources/work-package-resource';
import { CalendarDragDropService } from 'core-app/features/team-planner/team-planner/calendar-drag-drop.service';
import { IsolatedQuerySpace } from 'core-app/features/work-packages/directives/query-space/isolated-query-space';
import { WorkPackageNotificationService } from 'core-app/features/work-packages/services/notifications/work-package-notification.service';
import { UrlParamsHelperService } from 'core-app/features/work-packages/components/wp-query/url-params-helper';
import { WorkPackageViewFiltersService } from 'core-app/features/work-packages/routing/wp-view-base/view-services/wp-view-filters.service';
import { OpContentLoaderComponent } from 'core-app/shared/components/op-content-loader/op-content-loader.component';
import { ApiV3FilterBuilder } from 'core-app/shared/helpers/api-v3/api-v3-filter-builder';
import { SpotTextFieldComponent } from 'core-app/spot/components/text-field/text-field.component';
import { AddExistingPaneComponent } from './add-existing-pane.component';
import { NoResultsComponent } from 'core-app/shared/components/blankslate/no-results.component';

@Component({
  // eslint-disable-next-line @angular-eslint/component-selector
  selector: 'wp-single-card',
  template: '{{ workPackage.subject }}',
  changeDetection: ChangeDetectionStrategy.OnPush,
  standalone: false,
})
class WorkPackageCardStubComponent {
  @Input() workPackage:WorkPackageResource;
  @Input() selectedWhenOpen = false;
  @Input() showInfoButton = false;
  @Input() disabledInfo:unknown;
}

describe('AddExistingPaneComponent empty state', () => {
  function renderPane(messages:Record<string, string> = {}) {
    const response = new Subject<{ elements:WorkPackageResource[] }>();
    const get = vi.fn(() => response);
    TestBed.configureTestingModule({
      imports: [CommonModule, FormsModule, ContentLoaderModule, NoResultsComponent],
      declarations: [AddExistingPaneComponent, SpotTextFieldComponent, OpContentLoaderComponent, WorkPackageCardStubComponent],
      providers: [
        { provide: I18nService, useValue: { t: (key:string) => messages[key] ?? key } },
        { provide: IsolatedQuerySpace, useValue: { results: { values$: () => of({ elements: [] }) }, query: { value: undefined } } },
        { provide: ApiV3Service, useValue: { withOptionalProject: () => ({ work_packages: { filtered: () => ({ get }) } }) } },
        { provide: WorkPackageNotificationService, useValue: {} },
        { provide: CurrentProjectService, useValue: {} },
        { provide: UrlParamsHelperService, useValue: { filterBuilderFrom: () => new ApiV3FilterBuilder() } },
        { provide: OpWorkPackagesCalendarService, useValue: {} },
        { provide: CalendarDragDropService,
          useValue: {
            draggableWorkPackages$: new BehaviorSubject<WorkPackageResource[]>([]),
            registerDrag: vi.fn(),
            destroyDraggable: vi.fn(),
            workPackageDisabledExplanation: () => '',
          } },
        { provide: ActionsService, useValue: { ofType: () => EMPTY } },
        { provide: WorkPackageViewFiltersService, useValue: { updates$: () => EMPTY, currentlyVisibleFilters: [] } },
      ],
    });
    const fixture = TestBed.createComponent(AddExistingPaneComponent);
    fixture.detectChanges();
    const host = fixture.nativeElement as HTMLElement;

    return { fixture, host, view: within(host), response, get };
  }

  it('keeps the status mounted across loading and repeated empty searches without moving focus', async () => {
    const { host, view, response, get } = renderPane();
    const status = view.getByRole('status');
    const input = view.getByRole('textbox');
    expect(status).toHaveAttribute('aria-live', 'polite');
    expect(status).toHaveTextContent('js.team_planner.quick_add.empty_state');
    expect(within(status).getByRole('heading', { level: 3, name: 'js.team_planner.add_existing_title' })).toHaveClass('blankslate-heading');
    expect(status.querySelector('img')).toHaveAttribute('alt', '');
    input.focus();

    for (let cycle = 0; cycle < 2; cycle += 1) {
      fireEvent.input(input, { target: { value: `missing${cycle}` } });
      await vi.waitFor(() => expect(get).toHaveBeenCalledTimes(cycle + 1));
      await vi.waitFor(() => expect(status).toBeEmptyDOMElement());
      expect(status).not.toHaveClass('op-add-existing-pane--empty-state');
      const loader = host.querySelector('op-content-loader')!;
      expect(loader).toBeVisible();
      expect(getComputedStyle(loader).gridRowStart).toBe('2');
      expect(getComputedStyle(status).gridRowStart).toBe('2');
      expect(input).toHaveFocus();

      response.next({ elements: [] });

      await vi.waitFor(() => expect(status).toHaveTextContent('js.autocompleter.notFoundText'));
      expect(within(status).getByRole('heading', { level: 3, name: 'js.autocompleter.notFoundText' })).toHaveClass('blankslate-heading');
      expect(view.getByRole('status')).toBe(status);
      expect(status.querySelector('img')).toBeNull();
      expect(input).toHaveFocus();
    }

    fireEvent.input(input, { target: { value: '' } });
    await vi.waitFor(() => expect(status).toHaveTextContent('js.team_planner.quick_add.empty_state'));
    expect(status.querySelector('img')).toHaveAttribute('alt', '');
    expect(input).toHaveFocus();
  });

  it.each([264, 390])('keeps the Blankslate readable within a %ipx pane', async (width) => {
    const { fixture, host, view, response, get } = renderPane({
      'js.team_planner.add_existing_title': 'Add existing work packages',
      'js.team_planner.quick_add.empty_state': 'Use the search field to find work packages and drag them to the planner to assign it to someone and define start and end dates.',
      'js.autocompleter.notFoundText': 'No items found',
    });
    host.style.width = `${width}px`;
    host.style.height = '600px';
    await fixture.whenStable();

    const status = view.getByRole('status');
    const heading = within(status).getByRole('heading', { name: 'Add existing work packages' });
    const blankslate = status.querySelector('op-no-results')!;
    const statusRect = status.getBoundingClientRect();
    const blankslateRect = blankslate.getBoundingClientRect();
    const headingRect = heading.getBoundingClientRect();

    expect(blankslateRect.width).toBeGreaterThan(width / 2);
    expect(blankslateRect.width).toBeCloseTo(statusRect.width);
    expect(headingRect.height).toBeLessThan(100);
    expect(headingRect.left).toBeGreaterThanOrEqual(statusRect.left);
    expect(headingRect.right).toBeLessThanOrEqual(statusRect.right);

    fireEvent.input(view.getByRole('textbox'), { target: { value: 'missing' } });
    await vi.waitFor(() => expect(get).toHaveBeenCalledOnce());
    response.next({ elements: [] });
    const noResults = await within(status).findByRole('heading', { name: 'No items found' });
    const noResultsRect = noResults.getBoundingClientRect();
    const updatedStatusRect = status.getBoundingClientRect();

    expect(noResultsRect.height).toBeLessThan(100);
    expect(noResultsRect.left).toBeGreaterThanOrEqual(updatedStatusRect.left);
    expect(noResultsRect.right).toBeLessThanOrEqual(updatedStatusRect.right);
  });

  it('keeps work package results outside the empty-state status and in the content grid row', async () => {
    const { host, view, response, get } = renderPane();
    const status = view.getByRole('status');
    fireEvent.input(view.getByRole('textbox'), { target: { value: 'example' } });
    await vi.waitFor(() => expect(get).toHaveBeenCalledOnce());

    response.next({ elements: [{ id: '42', href: '/api/v3/work_packages/42', subject: 'Example work package' } as WorkPackageResource] });

    await vi.waitFor(() => expect(view.getByText('Example work package')).toBeVisible());
    const results = host.querySelector<HTMLDivElement>('.op-add-existing-pane--results')!;
    expect(view.getByRole('status')).toBe(status);
    expect(status).toBeEmptyDOMElement();
    expect(status).not.toContainElement(results);
    expect(status).not.toHaveAttribute('data-test-selector');
    expect(getComputedStyle(status).gridRowStart).toBe('2');
    expect(getComputedStyle(status).gridArea).toBe(getComputedStyle(results).gridArea);
  });
});
