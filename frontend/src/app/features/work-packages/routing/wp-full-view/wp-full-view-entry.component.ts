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

import { Component, input } from '@angular/core';
import {
  WorkPackageIsolatedQuerySpaceDirective,
} from 'core-app/features/work-packages/directives/query-space/wp-isolated-query-space.directive';
import { stringAttribute } from 'core-app/shared/helpers/angular/attribute-inputs';
import {
  WorkPackageFullViewContentComponent,
} from 'core-app/features/work-packages/routing/deferred-wp-content';
import { DeferredPageErrorComponent, DeferredPageLoadingComponent } from 'core-app/shared/components/deferred-elements/deferred-page-states';

/**
 * An entry component to be rendered by Rails which opens an isolated query space
 * for the work package full view
 */
@Component({
  hostDirectives: [WorkPackageIsolatedQuerySpaceDirective],
  imports: [DeferredPageLoadingComponent, DeferredPageErrorComponent, WorkPackageFullViewContentComponent],
  template: `
    @defer (on immediate) {
      <op-wp-full-view-content [workPackageId]="workPackageId()" [activeTab]="activeTab()" />
    } @loading (after 300ms) { <op-deferred-page-loading /> } @error { <op-deferred-page-error /> }
  `,
})
export class WorkPackageFullViewEntryComponent {
  readonly workPackageId = input('', { transform: stringAttribute('') });
  readonly activeTab = input('', { transform: stringAttribute('') });

  constructor() {
    document.body.classList.add('router--work-packages-full-view', 'router--work-packages-base');
  }
}
