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

import { Component, computed, input } from '@angular/core';
import type { WorkPackageTableConfigurationObject } from 'core-app/features/work-packages/components/wp-table/wp-table-configuration';
import type { QueryRequestParams } from 'core-app/features/work-packages/components/wp-query/url-params-helper';
import { booleanAttributeOr, jsonAttribute } from 'core-app/shared/helpers/angular/attribute-inputs';
import {
  WorkPackageIsolatedQuerySpaceDirective,
} from 'core-app/features/work-packages/directives/query-space/wp-isolated-query-space.directive';
import {
  WorkPackageEmbeddedTableContentComponent,
} from 'core-app/features/work-packages/routing/deferred-wp-content';

export const wpTableEntrySelector = 'wp-embedded-table-entry';

@Component({
  selector: wpTableEntrySelector,
  hostDirectives: [WorkPackageIsolatedQuerySpaceDirective],
  imports: [WorkPackageEmbeddedTableContentComponent],
  template: `
    @defer (on viewport; prefetch on idle) {
      <op-wp-embedded-table-content [queryProps]="tableQueryProps()" [initialLoadingIndicator]="initialLoadingIndicator()" [configuration]="configuration()" />
    } @placeholder {
      <div class="op-deferred-element--placeholder"></div>
    }
  `,
})
export class WorkPackageEmbeddedTableEntryComponent {
  readonly queryProps = input<Partial<QueryRequestParams>>({}, { transform: jsonAttribute<Partial<QueryRequestParams>>({}) });

  readonly configuration = input<WorkPackageTableConfigurationObject>({}, { transform: jsonAttribute<WorkPackageTableConfigurationObject>({}) });

  readonly initialLoadingIndicator = input(true, { transform: booleanAttributeOr(true) });

  // wp-embedded-table mutates its queryProps input (pageSize, page), so it gets a copy.
  protected readonly tableQueryProps = computed(() => ({ ...this.queryProps() }));
}
