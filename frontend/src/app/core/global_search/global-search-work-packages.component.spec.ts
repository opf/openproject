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

import { ComponentRef } from '@angular/core';
import { TestBed } from '@angular/core/testing';
import { I18nService } from 'core-app/core/i18n/i18n.service';
import { CurrentProjectService } from 'core-app/core/current-project/current-project.service';
import { HalResourceService } from 'core-app/features/hal/services/hal-resource.service';
import { IsolatedQuerySpace } from 'core-app/features/work-packages/directives/query-space/isolated-query-space';
import {
  WorkPackageViewFiltersService,
} from 'core-app/features/work-packages/routing/wp-view-base/view-services/wp-view-filters.service';
import { defineTestCustomElement } from 'core-app/shared/helpers/angular/custom-element.spec-helper';
import { GlobalSearchWorkPackagesComponent } from './global-search-work-packages.component';

describe('GlobalSearchWorkPackagesComponent as a custom element', () => {
  let filters:{ showKeywordSearchCheckbox:boolean; textFilterId:'search'|'hybridSearch' };
  let currentProject:{ id:string|null };

  beforeEach(() => {
    currentProject = { id: null };
    filters = { showKeywordSearchCheckbox: false, textFilterId: 'search' };
    TestBed.configureTestingModule({
      providers: [
        { provide: I18nService, useValue: { t: (key:string) => key } },
        { provide: HalResourceService, useValue: {} },
        { provide: WorkPackageViewFiltersService, useValue: filters },
        { provide: IsolatedQuerySpace, useValue: {} },
        { provide: CurrentProjectService, useValue: currentProject },
      ],
    });
    TestBed.overrideComponent(GlobalSearchWorkPackagesComponent, {
      set: { template: '', hostDirectives: [] },
    });
  });

  const instanceOf = (element:HTMLElement) => (
    (element as unknown as { ngElementStrategy:{ componentRef:ComponentRef<GlobalSearchWorkPackagesComponent> } })
      .ngElementStrategy.componentRef.instance
  );

  const filtersOf = (element:HTMLElement) => JSON.parse(instanceOf(element).queryProps.filters!) as unknown[];
  const sortByOf = (element:HTMLElement) => JSON.parse(instanceOf(element).queryProps.sortBy!) as unknown[];

  it('builds a text search from the search-term attribute', async () => {
    const custom = await defineTestCustomElement(GlobalSearchWorkPackagesComponent, { 'search-term': 'needle' });

    expect(filtersOf(custom.element)).toEqual([{ search: { operator: '**', values: ['needle'] } }]);
    expect(sortByOf(custom.element)).toEqual([['updatedAt', 'desc']]);
    expect(filters.showKeywordSearchCheckbox).toBe(false);
    expect(filters.textFilterId).toBe('search');
  });

  it('restricts to the current project from the scope attribute', async () => {
    const custom = await defineTestCustomElement(GlobalSearchWorkPackagesComponent, {
      'search-term': 'needle',
      scope: 'current_project',
    });

    expect(filtersOf(custom.element)).toContainEqual({ subprojectId: { operator: '!*', values: [] } });
  });

  it('adds no subproject filter in a project without the scope attribute', async () => {
    currentProject.id = '1';
    const custom = await defineTestCustomElement(GlobalSearchWorkPackagesComponent, { 'search-term': 'needle' });

    expect(filtersOf(custom.element)).toEqual([{ search: { operator: '**', values: ['needle'] } }]);
  });

  it('includes subprojects in a project from an empty scope attribute', async () => {
    currentProject.id = '1';
    const custom = await defineTestCustomElement(GlobalSearchWorkPackagesComponent, { 'search-term': 'needle', scope: '' });

    expect(filtersOf(custom.element)).toContainEqual({ subprojectId: { operator: '*', values: [] } });
  });

  it('uses hybrid search from a bare semantic-search-available attribute', async () => {
    const custom = await defineTestCustomElement(GlobalSearchWorkPackagesComponent, {
      'search-term': 'needle',
      'semantic-search-available': '',
    });

    expect(filters.showKeywordSearchCheckbox).toBe(true);
    expect(filters.textFilterId).toBe('hybridSearch');
    expect(filtersOf(custom.element)).toEqual([{ hybridSearch: { operator: '**', values: ['needle'] } }]);
    expect(sortByOf(custom.element)).toEqual([['hybridScore', 'desc']]);
  });

  it('uses keyword search from a bare keyword-search attribute', async () => {
    const custom = await defineTestCustomElement(GlobalSearchWorkPackagesComponent, {
      'search-term': 'needle',
      'semantic-search-available': '',
      'keyword-search': '',
    });

    expect(filters.showKeywordSearchCheckbox).toBe(true);
    expect(filters.textFilterId).toBe('search');
    expect(filtersOf(custom.element)).toEqual([{ search: { operator: '**', values: ['needle'] } }]);
  });

  it('defaults to unavailable semantic search without the attributes', async () => {
    const custom = await defineTestCustomElement(GlobalSearchWorkPackagesComponent, {});

    expect(instanceOf(custom.element).keywordSearch()).toBe(false);
    expect(instanceOf(custom.element).semanticSearchAvailable()).toBe(false);
    expect(instanceOf(custom.element).searchTerm()).toBe('');
    expect(instanceOf(custom.element).scope()).toBeUndefined();
  });

  it('restores the defaults when the attributes are removed', async () => {
    const custom = await defineTestCustomElement(GlobalSearchWorkPackagesComponent, {
      'keyword-search': '',
      'semantic-search-available': '',
    });
    await custom.remove('keyword-search');
    await custom.remove('semantic-search-available');

    expect(instanceOf(custom.element).keywordSearch()).toBe(false);
    expect(instanceOf(custom.element).semanticSearchAvailable()).toBe(false);
  });
});
