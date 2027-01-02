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

import { HalResource } from 'core-app/features/hal/resources/hal-resource';
import { HalSource } from 'core-app/features/hal/interfaces';
import { WorkPackageResource } from 'core-app/features/hal/resources/work-package-resource';
import { GlobalSearchInputComponent } from './global-search-input.component';

import { TestBed } from '@angular/core/testing';
import { Component, ChangeDetectionStrategy } from '@angular/core';
import { CommonModule } from '@angular/common';
import { provideHttpClient, withXhr } from '@angular/common/http';
import { provideHttpClientTesting } from '@angular/common/http/testing';
import { Observable, of, Subject } from 'rxjs';
import { map } from 'rxjs/operators';
import { vi } from 'vitest';
import { screen, waitFor } from '@testing-library/dom';
import { HalResourceNotificationService } from 'core-app/features/hal/services/hal-resource-notification.service';
import { States } from 'core-app/core/states/states.service';
import { GlobalSearchService } from 'core-app/core/global_search/services/global-search.service';
import { RecentItemsService } from 'core-app/core/recent-items.service';
import { OpenprojectAutocompleterModule } from 'core-app/shared/components/autocompleter/openproject-autocompleter.module';
import { IconModule } from 'core-app/shared/components/icon/icon.module';
import { OpTooltipDirective } from 'core-app/shared/components/primer/tooltip.directive';
import { defineTestCustomElement } from 'core-app/shared/helpers/angular/custom-element.spec-helper';

@Component({
  templateUrl: './global-search-input.component.html',
  imports: [CommonModule, OpenprojectAutocompleterModule, IconModule, OpTooltipDirective],
  changeDetection: ChangeDetectionStrategy.OnPush,
})
class TestGlobalSearchComponent extends GlobalSearchInputComponent {}

describe('global search projected options', () => {
  let header:HTMLElement;

  beforeEach(() => {
    header = document.createElement('header');
    header.className = 'op-app-header';
    document.body.append(header);
  });

  afterEach(() => {
    header.remove();
  });

  it('renders searched work packages through the shared work package option', async () => {
    await TestBed.configureTestingModule({
      imports: [TestGlobalSearchComponent],
      providers: [
        States, provideHttpClient(withXhr()), provideHttpClientTesting(),
        { provide: HalResourceNotificationService, useValue: {} },
        { provide: GlobalSearchService, useValue: {} },
        { provide: RecentItemsService, useValue: { recentItems$: of([]) } },
      ],
    }).compileComponents();
    const fixture = TestBed.createComponent(TestGlobalSearchComponent);
    const component = fixture.componentInstance;
    const workPackage = Object.create(WorkPackageResource.prototype) as WorkPackageResource;
    workPackage.$source = { id: 42, _links: {}, _embedded: {} };
    workPackage.subject = 'Needle in a thread';
    component.autocompleterOptions.getOptionsFn = () => of([
      { projectScope: 'all_projects', text: 'All projects' }, workPackage,
    ]);
    fixture.detectChanges();
    await waitFor(() => expect(component.ngSelectComponent.ngSelectInstance).toBeDefined());

    component.ngSelectComponent.ngSelectInstance.filter('Needle');

    expect(await screen.findByText('Needle in a thread')).toHaveClass('op-autocompleter--wp-subject');
    expect(await screen.findByText('All projects', { exact: false })).toHaveClass('global-search--project-scope');
  });
});

describe('GlobalSearchInputComponent as a custom element', () => {
  let header:HTMLElement;

  beforeEach(async () => {
    header = document.createElement('header');
    header.className = 'op-app-header';
    document.body.append(header);
    await TestBed.configureTestingModule({
      imports: [TestGlobalSearchComponent],
      providers: [
        States, provideHttpClient(withXhr()), provideHttpClientTesting(),
        { provide: HalResourceNotificationService, useValue: {} },
        { provide: GlobalSearchService, useValue: {} },
        { provide: RecentItemsService, useValue: { recentItems$: of([]) } },
      ],
    }).compileComponents();
  });

  afterEach(() => {
    header.remove();
  });

  it('labels the search from the placeholder attribute and follows later changes', async () => {
    const custom = await defineTestCustomElement(TestGlobalSearchComponent, { placeholder: 'Search in Acme' });
    const search = custom.element.querySelector('[role="search"]');

    expect(search).toHaveAttribute('aria-label', 'Search in Acme');

    await custom.set('placeholder', 'Find things');
    expect(search).toHaveAttribute('aria-label', 'Find things');

    await custom.remove('placeholder');
    expect(search).toHaveAttribute('aria-label', '');
  });
});

// followItem is verified through the prototype against a stand-in context, avoiding
// a real component instance whose many injected dependencies this branch never uses.
describe('GlobalSearchInputComponent#followItem', () => {
  let wpPathArgs:string[];
  let searchInScopeArgs:string[];
  let context:Pick<GlobalSearchInputComponent, 'wpPath'|'selectedItem'> & { searchInScope:(scope:string) => void };

  function callFollowItem(item:Parameters<GlobalSearchInputComponent['followItem']>[0]):void {
    GlobalSearchInputComponent.prototype.followItem.call(context, item);
  }

  beforeEach(() => {
    wpPathArgs = [];
    searchInScopeArgs = [];
    context = {
      wpPath: (id:string):string => {
        wpPathArgs.push(id);
        // A fragment keeps followItem's window.location assignment from navigating the runner.
        return '#stub';
      },
      selectedItem: undefined,
      searchInScope: (scope:string):void => {
        searchInScopeArgs.push(scope);
      },
    };
  });

  describe('when item is a work package resource', () => {
    // Build a real WorkPackageResource off its prototype and feed it a HAL $source,
    // so followItem exercises the production displayId getter rather than a stub.
    function buildWorkPackage(source:{ id:number, displayId?:string }):WorkPackageResource {
      const item = Object.create(WorkPackageResource.prototype) as WorkPackageResource;
      item.$source = source as unknown as HalSource;
      return item;
    }

    it('is recognized as a HalResource', () => {
      expect(buildWorkPackage({ id: 42 }) instanceof HalResource).toBe(true);
    });

    describe('in semantic mode (source carries a semantic displayId)', () => {
      let item:WorkPackageResource;

      beforeEach(() => {
        item = buildWorkPackage({ id: 42, displayId: 'PROJ-42' });
      });

      it('navigates via the semantic displayId, not the numeric id', () => {
        callFollowItem(item);
        expect(wpPathArgs).toEqual(['PROJ-42']);
        expect(wpPathArgs).not.toContain('42');
      });

      it('sets selectedItem to the item', () => {
        callFollowItem(item);
        expect(context.selectedItem).toBe(item);
      });
    });

    describe('in classic mode (source has only the numeric id)', () => {
      it('falls back to the numeric id through displayId', () => {
        callFollowItem(buildWorkPackage({ id: 42 }));
        expect(wpPathArgs).toEqual(['42']);
      });
    });
  });

  describe('when item is a scope option (not a HalResource)', () => {
    it('delegates to searchInScope and does not call wpPath', () => {
      callFollowItem({ projectScope: 'current_project', text: 'In this project ↵' });
      expect(searchInScopeArgs).toEqual(['current_project']);
      expect(wpPathArgs).toEqual([]);
    });
  });

  describe('when item is undefined', () => {
    it('does nothing', () => {
      callFollowItem(undefined);
      expect(wpPathArgs).toEqual([]);
      expect(searchInScopeArgs).toEqual([]);
    });
  });
});

interface SearchResults {
  workPackages:WorkPackageResource[];
  appended:boolean;
}

describe('GlobalSearchInputComponent search results', () => {
  let typeahead$:Subject<WorkPackageResource[]>;
  let semantic$:Subject<WorkPackageResource[]>;
  let component:GlobalSearchInputComponent;
  let emissions:SearchResults[];

  function workPackages(...ids:number[]):WorkPackageResource[] {
    return ids.map((id) => ({ id: id.toString() }) as WorkPackageResource);
  }

  function ids(results:SearchResults):number[] {
    return results.workPackages.map((wp) => Number(wp.id));
  }

  function search(semanticSearchAvailable = true, query = 'login'):void {
    Object.defineProperty(component, 'semanticSearchAvailable', { get: () => semanticSearchAvailable });
    const fetchSearchResults = (component as unknown as {
      fetchSearchResults:(query:string, idOnly:boolean) => Observable<SearchResults>
    }).fetchSearchResults.bind(component);
    fetchSearchResults(query, false).subscribe((results) => emissions.push(results));
  }

  beforeEach(() => {
    typeahead$ = new Subject();
    semantic$ = new Subject();
    emissions = [];
    component = Object.create(GlobalSearchInputComponent.prototype) as GlobalSearchInputComponent;
    Object.defineProperty(component, 'apiV3Service', {
      value: {
        work_packages: {
          filterByTypeaheadOrId: () => ({ get: () => typeahead$.pipe(map((elements) => ({ elements }))) }),
          filterBySemanticTypeahead: () => ({ get: () => semantic$.pipe(map((elements) => ({ elements }))) }),
        },
      },
    });
  });

  afterEach(() => {
    vi.useRealTimers();
  });

  it('shows the first typeahead results, then appends the semantic ones and the remaining typeahead ones', () => {
    search();
    typeahead$.next(workPackages(1, 2, 3, 4, 5, 6, 7));
    semantic$.next(workPackages(10, 11));

    expect(emissions.map(ids)).toEqual([[1, 2, 3, 4, 5], [1, 2, 3, 4, 5, 10, 11, 6, 7]]);
    expect(emissions.map((results) => results.appended)).toEqual([false, true]);
  });

  it('drops semantic results already shown and moves up those further down the typeahead results', () => {
    search();
    typeahead$.next(workPackages(1, 2, 3, 4, 5, 6, 7));
    semantic$.next(workPackages(2, 7, 10));

    expect(ids(emissions[1])).toEqual([1, 2, 3, 4, 5, 7, 10, 6]);
  });

  it('caps the semantic results', () => {
    search();
    typeahead$.next(workPackages(1));
    semantic$.next(workPackages(10, 11, 12, 13, 14, 15, 16));

    expect(ids(emissions[1])).toEqual([1, 10, 11, 12, 13, 14]);
  });

  it('shows everything at once when the semantic results arrive first', () => {
    search();
    semantic$.next(workPackages(10));
    typeahead$.next(workPackages(1, 2, 3, 4, 5, 6));

    expect(emissions.map(ids)).toEqual([[1, 2, 3, 4, 5, 10, 6]]);
    expect(emissions[0].appended).toBe(false);
  });

  it('appends the remaining typeahead results when the semantic request fails', () => {
    search();
    typeahead$.next(workPackages(1, 2, 3, 4, 5, 6));
    semantic$.error(new Error('embedding failed'));

    expect(emissions.map(ids)).toEqual([[1, 2, 3, 4, 5], [1, 2, 3, 4, 5, 6]]);
  });

  it('appends the remaining typeahead results when the semantic request times out', () => {
    vi.useFakeTimers();
    search();
    typeahead$.next(workPackages(1, 2, 3, 4, 5, 6));

    vi.advanceTimersByTime(2000);
    semantic$.next(workPackages(10));

    expect(emissions.map(ids)).toEqual([[1, 2, 3, 4, 5], [1, 2, 3, 4, 5, 6]]);
  });

  it('shows all typeahead results when semantic search is unavailable', () => {
    search(false);
    typeahead$.next(workPackages(1, 2, 3, 4, 5, 6));

    expect(emissions.map(ids)).toEqual([[1, 2, 3, 4, 5, 6]]);
  });

  it('shows all typeahead results for queries too short to search by meaning', () => {
    search(true, 'lo');
    typeahead$.next(workPackages(1, 2, 3, 4, 5, 6));

    expect(emissions.map(ids)).toEqual([[1, 2, 3, 4, 5, 6]]);
  });
});
