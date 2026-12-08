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

import { Component, OnDestroy, input } from '@angular/core';
import { stringAttribute } from 'core-app/shared/helpers/angular/attribute-inputs';
import {
  WorkPackageIsolatedQuerySpaceDirective,
} from 'core-app/features/work-packages/directives/query-space/wp-isolated-query-space.directive';
import { CalendarPageContentComponent } from 'core-app/features/calendar/deferred-calendar-content';
import { DeferredPageErrorComponent, DeferredPageLoadingComponent } from 'core-app/shared/components/deferred-elements/deferred-page-states';

@Component({
  hostDirectives: [WorkPackageIsolatedQuerySpaceDirective],
  imports: [DeferredPageLoadingComponent, DeferredPageErrorComponent, CalendarPageContentComponent],
  template: '@defer (on immediate) { <op-wp-calendar-page-content [queryId]="queryId()" /> } @loading (after 300ms) { <op-deferred-page-loading /> } @error { <op-deferred-page-error /> }',
})
export class CalendarEntryComponent implements OnDestroy {
  readonly queryId = input('', { transform: stringAttribute('') });

  constructor() {
    document.body.classList.add('router--calendar');
  }

  ngOnDestroy() {
    document.body.classList.remove('router--calendar');
  }
}
