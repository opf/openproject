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

import { ChangeDetectionStrategy, Component, Input, OnInit, Output, inject } from '@angular/core';
import { I18nService } from 'core-app/core/i18n/i18n.service';
import { DebouncedEventEmitter } from 'core-app/shared/helpers/rxjs/debounced-event-emitter';
import { UntilDestroyedMixin } from 'core-app/shared/helpers/angular/until-destroyed.mixin';
import { componentDestroyed } from '@w11k/ngx-componentdestroyed';
import { QueryFilterInstanceResource, queryFilterValueId } from 'core-app/features/hal/resources/query-filter-instance-resource';
import { SelectionControl } from 'core-app/shared/components/autocompleter/selection/selection-adapter';
import { createProjectFilterSelectionAdapter } from '../filter-selection';
import { ApiV3Service } from 'core-app/core/apiv3/api-v3.service';
import { CurrentProjectService } from 'core-app/core/current-project/current-project.service';
import { firstValueFrom } from 'rxjs';
import { HalResource } from 'core-app/features/hal/resources/hal-resource';
import { IAPIFilter } from 'core-app/shared/components/autocompleter/op-autocompleter/typings';

@Component({
  selector: 'op-filter-project',
  templateUrl: './filter-project.component.html',
  changeDetection: ChangeDetectionStrategy.OnPush,
  standalone: false,
})
export class FilterProjectComponent extends UntilDestroyedMixin implements OnInit {
  readonly I18n = inject(I18nService);
  readonly apiV3Service = inject(ApiV3Service);
  readonly currentProjectService = inject(CurrentProjectService);

  @Input() public shouldFocus = false;

  @Input() public set filter(filter:QueryFilterInstanceResource) {
    this.currentFilter = filter;
    this.latestLookup += 1;
    this.selection.bridge.load(filter.values);
  }

  public get filter():QueryFilterInstanceResource {
    return this.currentFilter;
  }

  private currentFilter:QueryFilterInstanceResource;

  private latestLookup = 0;

  @Output() public filterChanged = new DebouncedEventEmitter<QueryFilterInstanceResource>(componentDestroyed(this), 0);

  readonly selection = createProjectFilterSelectionAdapter();

  additionalProjectApiFilters:IAPIFilter[] = [];

  ngOnInit():void {
    const projectID = this.currentProjectService.id;

    this.additionalProjectApiFilters.push({ name: 'active', operator: '=', values: ['t'] });

    if (projectID && (this.filter.id === 'subprojectId' || this.filter.id === 'onlySubproject')) {
      this.additionalProjectApiFilters.push({ name: 'ancestor', operator: '=', values: [projectID] });
    }
  }

  async onChange(val:unknown, control?:SelectionControl):Promise<void> {
    if (val === this.filter.values || val === undefined) {
      return;
    }

    this.selection.bridge.accept(val, control);
    const state = this.selection.state();
    if (state.kind !== 'ready') {
      return;
    }

    const lookup = ++this.latestLookup;
    const filter = this.filter;

    if (state.value.length === 0) {
      filter.values.length = 0;
      this.filterChanged.emit(filter);
      return;
    }

    // The project autocompleter does not return HalResources, but most filters want them.
    // Here we change from one to the other
    let projects:HalResource[];
    try {
      const collection = await firstValueFrom(
        this.apiV3Service.projects.list({
          filters: [
            ['id', '=', state.value.flatMap((reference) => queryFilterValueId(reference) ?? []).map(String)],
          ],
        }),
      );
      projects = collection.elements;
    } catch {
      if (lookup === this.latestLookup) {
        this.selection.bridge.load(filter.values);
        window.ErrorReporter.captureMessage('query-filter-project:lookup-failed');
      }
      return;
    }

    if (lookup !== this.latestLookup) {
      return;
    }

    filter.values = projects;
    this.selection.bridge.load(projects);
    this.filterChanged.emit(filter);
  }
}
