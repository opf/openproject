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

import { isEqual, pick } from 'lodash-es';
import { MultiInputState } from '@openproject/reactivestates';
import { WorkPackageResource } from 'core-app/features/hal/resources/work-package-resource';
import { Injector } from '@angular/core';
import { debugLog } from 'core-app/shared/helpers/debug_output';
import { StateCacheService } from 'core-app/core/apiv3/cache/state-cache.service';
import { LazyInject } from 'core-app/shared/helpers/angular/lazy-inject.decorator';
import { SchemaCacheService } from 'core-app/core/schemas/schema-cache.service';
import isNewResource from 'core-app/features/hal/helpers/is-new-resource';
import { missingExcludedProperties } from 'core-app/features/hal/helpers/excluded-properties';
import { CustomActionResource } from 'core-app/features/hal/resources/custom-action-resource';

export class WorkPackageCache extends StateCacheService<WorkPackageResource> {
  @LazyInject() private schemaCacheService:SchemaCacheService;

  constructor(
    readonly injector:Injector,
    state:MultiInputState<WorkPackageResource>,
    private readonly reload:(id:string) => void = () => undefined,
  ) {
    super(state);
  }

  updateValue(id:string, val:WorkPackageResource):Promise<WorkPackageResource> {
    return this.schemaCacheService.ensureLoaded(val).then(() => {
      this.putValue(id, val);
      return val;
    });
  }

  updateWorkPackage(wp:WorkPackageResource, immediate = false):Promise<WorkPackageResource> {
    if (isNewResource(wp)) {
      return super.updateValue(wp.id!, wp);
    }

    const currentState = this.multiState.get(wp.id!);
    const { value, outdated } = this.completeFrom(wp, currentState.value);

    let update:Promise<WorkPackageResource>;
    if (immediate) {
      update = super.updateValue(value.id!, value);
    } else {
      // Preserve the full custom actions data if it exists in the current state
      if (currentState.hasValue()) {
        this.preserveCustomActionsData(value, currentState.value!);
      }

      update = this.updateValue(value.id!, value);
    }

    return update.then((updated) => {
      if (outdated) this.reload(updated.id!);
      return updated;
    });
  }

  updateWorkPackageList(list:WorkPackageResource[], skipOnIdentical = true) {
    list.forEach((wp) => {
      const workPackageId = wp.id!;
      const state = this.multiState.get(workPackageId);

      // If the work package is new, ignore the schema
      if (isNewResource(wp)) {
        state.putValue(wp);
        return;
      }

      // Preserve custom actions data if it exists in the current state
      if (state.hasValue()) {
        this.preserveCustomActionsData(wp, state.value!);
      }

      // Ensure the schema is loaded
      // so that no consumer needs to call schema#$load manually
      void this.schemaCacheService.ensureLoaded(wp).then(() => {
        const { value, outdated } = this.completeFrom(wp, state.value);

        // Check if the work package has changed
        if (skipOnIdentical && state.hasValue() && isEqual(state.value!.$source, value.$source)) {
          debugLog('Skipping identical work package from updating');
          return;
        }

        state.putValue(value);

        if (outdated) this.reload(workPackageId);
      });
    });
  }

  // Views showing excluded properties (e.g. the split view's description) must not lose them
  // when a collection reload replaces the cached work package.
  private completeFrom(
    wp:WorkPackageResource,
    current:WorkPackageResource|undefined,
  ):{ value:WorkPackageResource, outdated:boolean } {
    const missing = missingExcludedProperties(wp);
    if (!current || missing.length === 0) {
      return { value: wp, outdated: false };
    }

    const retained = pick(current.$source, missing.filter((key) => Object.hasOwn(current.$source, key)));
    if (Object.keys(retained).length === 0) {
      return { value: wp, outdated: false };
    }

    const value = wp.$copy<WorkPackageResource>(retained);
    value.retainFrom(wp);

    return { value, outdated: current.lockVersion !== wp.lockVersion };
  }

  private preserveCustomActionsData(
    wp:WorkPackageResource,
    currentWp:WorkPackageResource,
  ):void {
    if (currentWp.customActions && Array.isArray(currentWp.customActions)) {
      const existingActions = new Map(
        currentWp.customActions.map(
          (action:CustomActionResource) => [action.name, action],
        ),
      );

      if (wp.customActions && Array.isArray(wp.customActions)) {
        wp.customActions = wp.customActions.map(
          (action:CustomActionResource) => {
            const existingAction = existingActions.get(action.name);
            return existingAction || action;
          },
        );
      }
    }
  }
}
