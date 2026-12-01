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
  ChangeDetectionStrategy,
  ChangeDetectorRef,
  Component,
  ElementRef, inject,
  Input,
  OnDestroy,
  OnInit,
  Renderer2,
} from '@angular/core';
import { I18nService } from 'core-app/core/i18n/i18n.service';
import { HalResourceService } from 'core-app/features/hal/services/hal-resource.service';
import {
  WorkPackageTableConfigurationObject,
} from 'core-app/features/work-packages/components/wp-table/wp-table-configuration';
import { IsolatedQuerySpace } from 'core-app/features/work-packages/directives/query-space/isolated-query-space';
import {
  WorkPackageViewFiltersService,
} from 'core-app/features/work-packages/routing/wp-view-base/view-services/wp-view-filters.service';
import { UntilDestroyedMixin } from 'core-app/shared/helpers/angular/until-destroyed.mixin';
import {
  WorkPackageIsolatedQuerySpaceDirective,
} from 'core-app/features/work-packages/directives/query-space/wp-isolated-query-space.directive';
import { QueryRequestParams } from 'core-app/features/work-packages/components/wp-query/url-params-helper';
import { populateInputsFromDataset } from 'core-app/shared/components/dataset-inputs';
import { CurrentProjectService } from 'core-app/core/current-project/current-project.service';
import { ApiV3Service } from 'core-app/core/apiv3/api-v3.service';
import { UrlParamsHelperService } from 'core-app/features/work-packages/components/wp-query/url-params-helper';
import { ApiV3FilterBuilder } from 'core-app/shared/helpers/api-v3/api-v3-filter-builder';
import { QueryResource } from 'core-app/features/hal/resources/query-resource';
import { forkJoin, Observable, of } from 'rxjs';
import { catchError, map, switchMap } from 'rxjs/operators';

@Component({
  selector: 'opce-global-search-work-packages',
  changeDetection: ChangeDetectionStrategy.OnPush,
  hostDirectives: [WorkPackageIsolatedQuerySpaceDirective],
  template: `
    <wp-embedded-table [queryProps]="queryProps"
                       [configuration]="tableConfiguration" />
  `,
  standalone: false,
})
export class GlobalSearchWorkPackagesComponent extends UntilDestroyedMixin implements OnInit, OnDestroy {
  @Input() public searchTerm:string;

  @Input() public scope:'all'|'current_project'|'';

  @Input() public hybridSearchAvailable = false;

  public queryProps:Partial<QueryRequestParams>;

  readonly elementRef = inject<ElementRef<HTMLElement>>(ElementRef);
  readonly renderer= inject(Renderer2);
  readonly I18n= inject(I18nService);
  readonly halResourceService= inject(HalResourceService);
  readonly wpTableFilters= inject(WorkPackageViewFiltersService);
  readonly querySpace= inject(IsolatedQuerySpace);
  readonly currentProject= inject(CurrentProjectService);
  readonly cdRef= inject(ChangeDetectorRef);
  readonly apiV3Service = inject(ApiV3Service);
  readonly urlParamsHelper = inject(UrlParamsHelperService);

  public tableConfiguration:WorkPackageTableConfigurationObject = {
    actionsColumnEnabled: false,
    columnMenuEnabled: true,
    contextMenuEnabled: false,
    inlineCreateEnabled: false,
    withFilters: true,
    showFilterButton: true,
    filterButtonText: this.I18n.t('js.button_advanced_filter'),
  };

  constructor() {
    super();
    populateInputsFromDataset(this);
  }

  ngOnInit():void {
    this.setQueryProps();

    if (this.hybridSearchAvailable) {
      this.markSemanticMatches();
    }
  }

  // TMP: tints the rows matched semantically (green) and by both text and meaning
  // (blue), for testing. The semantic typeahead filter with the table's other filters
  // yields the same nearest neighbors as the hybrid search filter; the text matches
  // are only looked up among the rows on the current page.
  private markSemanticMatches():void {
    const style = this.renderer.createElement('style') as HTMLStyleElement;
    this.renderer.appendChild(this.elementRef.nativeElement, style);

    this.querySpace.results
      .values$()
      .pipe(
        switchMap((results) => {
          const query = this.querySpace.query.value;
          const pageIds = results.elements.map((wp) => wp.id!);
          if (!query || pageIds.length === 0) {
            return of([[], []] as string[][]);
          }

          return forkJoin([
            this.matchIds(query, 'semanticTypeahead'),
            this.matchIds(query, 'search', pageIds),
          ]);
        }),
        this.untilDestroyed(),
      )
      .subscribe(([semanticIds, textIds]) => {
        const both = semanticIds.filter((id) => textIds.includes(id));
        const semanticOnly = semanticIds.filter((id) => !textIds.includes(id));

        style.textContent = [
          this.rowBackgroundRule(semanticOnly, 'var(--bgColor-success-muted)'),
          this.rowBackgroundRule(both, 'var(--bgColor-accent-muted)'),
        ].join('\n');
      });
  }

  private rowBackgroundRule(ids:string[], color:string):string {
    if (ids.length === 0) {
      return '';
    }

    return `${ids.map((id) => `.wp-row-${id} > *`).join(', ')} { background-color: ${color}; }`;
  }

  private matchIds(query:QueryResource, searchFilterId:string, amongIds?:string[]):Observable<string[]> {
    const filters = this.urlParamsHelper.buildV3GetFilters(query.filters);
    if (!filters.some((filter) => 'hybridSearch' in filter)) {
      return of([]);
    }

    const builder = new ApiV3FilterBuilder();
    filters.forEach((filter) => {
      Object.entries(filter).forEach(([id, { operator, values }]) => {
        builder.add(id === 'hybridSearch' ? searchFilterId : id, operator, values);
      });
    });
    if (amongIds) {
      builder.add('id', '=', amongIds);
    }

    return this.apiV3Service
      .withOptionalProject(query.project?.id)
      .work_packages
      .filtered(builder, { pageSize: String(Math.max(amongIds?.length ?? 0, 100)) })
      .get()
      .pipe(
        map((collection) => collection.elements.map((wp) => wp.id!)),
        catchError(() => of([])),
      );
  }

  private get searchFilterId():string {
    return this.hybridSearchAvailable ? 'hybridSearch' : 'search';
  }

  private get searchSortBy():[string, string][] {
    return this.hybridSearchAvailable ? [['hybridScore', 'desc']] : [['updatedAt', 'desc']];
  }

  private setQueryProps():void {
    /* eslint-disable-next-line @typescript-eslint/no-explicit-any */
    const filters:any[] = [];
    let columns = ['id', 'project', 'subject', 'type', 'status', 'updatedAt'];

    if (this.searchTermIsId) {
      filters.push({
        id: {
          operator: '=',
          values: [this.searchTermWithoutHash],
        },
      });
    } else if (this.searchTerm.length > 0) {
      filters.push({
        [this.searchFilterId]: {
          operator: '**',
          values: [this.searchTerm],
        },
      });
    }

    if (this.scope === 'current_project') {
      filters.push({
        subprojectId: {
          operator: '!*',
          values: [],
        },
      });
      columns = ['id', 'subject', 'type', 'status', 'updatedAt'];
    }

    if (this.scope === '' && this.currentProject.id) {
      filters.push({
        subprojectId: {
          operator: '*',
          values: [],
        },
      });
    }

    this.queryProps = {
      'columns[]': columns,
      filters: JSON.stringify(filters),
      sortBy: JSON.stringify(this.searchSortBy),
      showHierarchies: false,
    };
  }

  public get searchTermIsId():boolean {
    return this.searchTermWithoutHash !== this.searchTerm;
  }

  public get searchTermWithoutHash():string {
    if (/^#(\d+)/.exec(this.searchTerm)) {
      return this.searchTerm.substr(1);
    }
    return this.searchTerm;
  }
}
