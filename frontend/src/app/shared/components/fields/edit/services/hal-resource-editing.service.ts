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
  combine, deriveRaw, InputState, multiInput, State, StatesGroup,
} from '@openproject/reactivestates';
import { filter, map } from 'rxjs/operators';
import { Injectable, Injector, inject } from '@angular/core';
import { Subject } from 'rxjs';
import { FormResource } from 'core-app/features/hal/resources/form-resource';
import { ChangeMap } from 'core-app/shared/components/fields/changeset/changeset';
import { ResourceChangeset } from 'core-app/shared/components/fields/changeset/resource-changeset';
import { HalResource } from 'core-app/features/hal/resources/hal-resource';
import { HookService } from 'core-app/features/plugins/hook-service';
import { HalEventsService } from 'core-app/features/hal/services/hal-events.service';
import { StateCacheService } from 'core-app/core/apiv3/cache/state-cache.service';
import isNewResource from 'core-app/features/hal/helpers/is-new-resource';
import { CallableHalLink } from 'core-app/features/hal/hal-link/hal-link';
import { HalError } from 'core-app/features/hal/services/hal-error';
import { ConfigurationService } from 'core-app/core/config/configuration.service';
import {
  attributesChangedSince,
  attributesToCompare,
} from 'core-app/shared/components/fields/changeset/concurrent-edit-merge';

class ChangesetStates extends StatesGroup {
  name = 'Changesets';

  changesets = multiInput<ResourceChangeset>();

  constructor() {
    super();
    this.initializeMembers();
  }
}

/**
 * Wrapper class for the saved change of a work package,
 * used to access the previous save and or previous state
 * of the work package (e.g., whether it was new).
 */
export class ResourceChangesetCommit<T extends HalResource = HalResource> {
  /**
   * The work package id of the change
   * (This is the new work package ID if +wasNew+ is true.
   */
  public readonly id:string;

  /**
   * The resulting, saved work package.
   */
  public readonly resource:T;

  /** Whether the commit saved an initial work package */
  public readonly wasNew:boolean = false;

  /** The previous changes */
  public readonly changes:ChangeMap;

  /**
   * Create a change commit from the change object
   * @param change The change object that resulted in the save
   * @param saved The returned work package
   */
  constructor(change:ResourceChangeset<T>, saved:T) {
    this.id = saved.id!.toString();
    this.wasNew = isNewResource(change.pristineResource);
    this.resource = saved;
    this.changes = change.changeMap;
  }
}

export interface ResourceSaveOptions {
  loadForm?:boolean;
}

export type ResourceChangesetClass = new(...args:ConstructorParameters<typeof ResourceChangeset>) => ResourceChangeset;

@Injectable()
export class HalResourceEditingService extends StateCacheService<ResourceChangeset> {
  protected readonly injector = inject(Injector);
  protected readonly halEvents = inject(HalEventsService);
  protected readonly hook = inject(HookService);
  protected readonly configuration = inject(ConfigurationService);

  /** Committed / saved changes to work packages observable */
  public committedChanges = new Subject<ResourceChangesetCommit>();

  constructor() {
    super(new ChangesetStates().changesets);
  }

  public async save<V extends HalResource, T extends ResourceChangeset<V>>(
    change:T,
    options:ResourceSaveOptions = {},
  ):Promise<ResourceChangesetCommit<V>> {
    let savedResource:V;
    try {
      savedResource = await this.sendChanges(change, options);
    } catch (error:unknown) {
      // Someone else saved in between: send the changes again on top of the current
      // version, unless that save touched the same (or linked) attributes.
      if (!await this.rebaseAfterConflict(change, error)) {
        throw error;
      }
      savedResource = await this.sendChanges(change, options);
    }

    // Initialize any potentially new HAL values
    savedResource.retainFrom(change.pristineResource);

    await this.onSaved(savedResource);

    // Complete the change
    return this.complete(change, savedResource);
  }

  /**
   * Moves a change that was refused with an update conflict onto the current version of its
   * resource, when nobody else changed what this change changes.
   *
   * @returns true when the change can be sent again, false for a real conflict, another error
   *   or a disabled work_package_concurrent_edit_merge feature flag.
   */
  public async rebaseAfterConflict<V extends HalResource, T extends ResourceChangeset<V>>(change:T, error:unknown):Promise<boolean> {
    if (!this.isUpdateConflict(error) || !this.concurrentEditMergeEnabled()) {
      return false;
    }

    const original = change.pristineResource;
    const self = original.$links.self as CallableHalLink|undefined;
    if (isNewResource(original) || !self) {
      return false;
    }

    let current:V;
    try {
      current = await self() as V;
    } catch {
      return false;
    }

    const compared = attributesToCompare(change.changedAttributes);
    if (attributesChangedSince(original, current, compared).length > 0) {
      return false;
    }

    current.retainFrom(original);
    // The edit state re-applies the cached resource as the change's base on every push,
    // so the cache has to hold the current version too (this also shows the other user's changes).
    if (current.state) {
      await current.push(current);
    }
    change.updatePristineResource(current);
    await change.getForm(true);
    return true;
  }

  private async sendChanges<V extends HalResource, T extends ResourceChangeset<V>>(
    change:T,
    { loadForm = true }:ResourceSaveOptions,
  ):Promise<V> {
    // The form request behind the payload is refused with the same conflict as the update.
    const payload = await change.buildRequestPayload({ loadForm });
    return await (change.pristineResource.$links.updateImmediately as CallableHalLink)(payload) as V;
  }

  private isUpdateConflict(error:unknown):boolean {
    return error instanceof HalError && error.errorIdentifier.endsWith(':UpdateConflict');
  }

  private concurrentEditMergeEnabled():boolean {
    return this.configuration.activeFeatureFlags.includes('workPackageConcurrentEditMerge');
  }

  /**
   * Mark the given change as completed, notify changes
   * and reset it.
   */
  private complete<V extends HalResource, T extends ResourceChangeset<V>>(change:T, saved:V):ResourceChangesetCommit<V> {
    const commit = new ResourceChangesetCommit<V>(change, saved);
    this.committedChanges.next(commit);
    this.reset(change);

    const eventType = commit.wasNew ? 'created' : 'updated';
    this.halEvents.push(commit.resource, { eventType, commit });

    return commit;
  }

  /**
   * Reset the given change, either due to cancelling or successful submission.
   * @param change
   */
  public reset<V extends HalResource, T extends ResourceChangeset<V>>(change:T) {
    change.clear();
    this.clearSome(change.href);
  }

  /**
   * Returns the typed state value. Use this to get a changeset
   * for a subtype of ResourceChangeset<HalResource>.
   * @param resource
   */
  public typedState<V extends HalResource, T extends ResourceChangeset<V>>(resource:V):State<T> {
    return this.multiState.get(resource.href!) as InputState<T>;
  }

  /**
   * Create a new changeset for the given work package, discarding any previous changeset that might exist.
   *
   * @param resource
   * @param form
   *
   * @return The state for the created changeset
   */
  public edit<V extends HalResource, T extends ResourceChangeset<V>>(resource:V, form?:FormResource):T {
    const state = this.multiState.get(resource.href!) as InputState<T>;
    const changeset = this.newChangeset(resource, state, form);

    state.putValue(changeset);

    return changeset;
  }

  protected newChangeset<V extends HalResource, T extends ResourceChangeset<V>>(resource:V, state:InputState<T>, form?:FormResource):T {
    // we take the last registered group component which means that
    // plugins will have their say if they register for it.
    const cls = this.hook.call('halResourceChangesetClass', resource).pop() || ResourceChangeset;
    return new cls(resource, state, form) as T;
  }

  /**
   * Start or continue editing the work package with a given edit context
   * @param fallback Fallback resource to use
   * @return {ResourceChangeset} Change object to work on
   */
  public changeFor<V extends HalResource, T extends ResourceChangeset<V>>(fallback:V):T {
    const state = this.multiState.get(fallback.href!) as InputState<T>;
    let resource = fallback;
    if (fallback.state) {
      resource = fallback.state.getValueOr(fallback);
    }
    const changeset = state.value;

    // If there is no changeset, or
    // If there is an empty one for a older work package reference
    // build a new changeset
    if (changeset && !changeset.isEmpty()) {
      return changeset;
    }

    if (!changeset) {
      return this.edit<V, T>(resource);
    }

    if (Object.hasOwn(resource, 'lockVersion') && (changeset.pristineResource.lockVersion as number) < (resource.lockVersion as number)) {
      return this.edit<V, T>(resource);
    }

    changeset.updatePristineResource(resource);
    return changeset;
  }

  /**
   * Get a temporary view on the resource being edited.
   * IF there is a changeset:
   *   - Merge the changeset, including its form, into the work package resource
   * IF there is no changeset:
   *   - The work package itself is returned.
   *
   *  This resource has a read only index signature to make it clear it is NOT
   *  meant for editing.
   *
   * @return {State<HalResource>}
   */
  public temporaryEditResource<V extends HalResource, T extends ResourceChangeset<V>>(resource:V):State<V> {
    const combined = combine(resource.state! as State<V>, this.typedState<V, T>(resource));

    return deriveRaw(combined,
      ($) => $
        .pipe(
          filter(([resource, _]) => !!resource),
          map(([resource, change]) => {
            if (change) {
              change.updatePristineResource(resource!);
              return change.projectedResource;
            }

            return resource;
          }),
        ));
  }

  public stopEditing(resource:HalResource|{ href:string }) {
    this.multiState.get(resource.href!).clear();
  }

  protected onSaved(saved:HalResource):Promise<unknown> {
    if (saved.state) {
      return saved.push(saved);
    }

    return Promise.resolve();
  }
}
