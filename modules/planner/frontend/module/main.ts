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

import { HttpClient } from '@angular/common/http';
import { CUSTOM_ELEMENTS_SCHEMA, Injector, NgModule, inject } from '@angular/core';
import { fromEvent, Observable } from 'rxjs';
import { map, startWith, switchMap } from 'rxjs/operators';
import { ConfigurationService } from 'core-app/core/config/configuration.service';
import { CurrentUserService } from 'core-app/core/current-user/current-user.service';
import { I18nService } from 'core-app/core/i18n/i18n.service';
import { PathHelperService } from 'core-app/core/path-helper/path-helper.service';
import { WorkPackageResource } from 'core-app/features/hal/resources/work-package-resource';
import {
  WorkPackageTabsService,
} from 'core-app/features/work-packages/components/wp-tabs/services/wp-tabs/wp-tabs.service';
import { pinnedProjectId } from 'core-app/shared/helpers/projects/compare-projects';
import { OpSharedModule } from 'core-app/shared/shared.module';
import { TodosTabComponent } from './todos-tab/todos-tab.component';

const TODOS_CHANGED = 'op-dispatched:planner-discussions-changed';

export function workPackageOpenTodosCount(workPackage:WorkPackageResource, injector:Injector):Observable<number> {
  const { staticBase } = injector.get(PathHelperService);
  const http = injector.get(HttpClient);
  const url = `${staticBase}/planner/work_packages/${workPackage.id!}/todos/count`;

  return fromEvent(document, TODOS_CHANGED).pipe(
    startWith(null),
    switchMap(() => http.get<{ count:number }>(url)),
    map(({ count }) => count),
  );
}

@NgModule({
  imports: [OpSharedModule],
  declarations: [TodosTabComponent],
  exports: [TodosTabComponent],
  schemas: [CUSTOM_ELEMENTS_SCHEMA],
})
export class PluginModule {
  constructor() {
    const injector = inject(Injector);

    injector.get(WorkPackageTabsService).registerAfter('activity', {
      id: 'todos',
      component: TodosTabComponent,
      name: injector.get(I18nService).t('js.work_packages.tabs.todos'),
      count: workPackageOpenTodosCount,
      displayable: (workPackage) => injector.get(ConfigurationService).activeFeatureFlags.includes('planner')
        && injector.get(CurrentUserService).isLoggedIn
        && workPackage.project.id !== pinnedProjectId(),
    });
  }
}
