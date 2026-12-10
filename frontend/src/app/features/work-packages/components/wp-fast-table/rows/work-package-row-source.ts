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

import { computed, DestroyRef, inject, Injectable, Injector, Signal, signal } from '@angular/core';
import { QueryClient } from '@tanstack/angular-query';
import { Observable, Subject } from 'rxjs';
import { ApiV3Service } from 'core-app/core/apiv3/api-v3.service';
import { States } from 'core-app/core/states/states.service';
import { WorkPackageResource } from 'core-app/features/hal/resources/work-package-resource';
import { WorkPackageListPopulation } from './work-package-list-population';

const ROW_KEY = ['work-packages', 'table-row'] as const;

let nextScope = 0;

/**
 * The rows of one work package table.
 *
 * Rows may be slim (loaded with excluded properties). They live under their own key in the query cache, per table,
 * so that they are never taken for a complete work package or for another table's rows.
 */
@Injectable()
export class WorkPackageRowSource {
  private readonly queryClient = inject(QueryClient);

  private readonly states = inject(States);
  private readonly injector = inject(Injector);

  private readonly listPopulation = inject(WorkPackageListPopulation);

  private readonly scopeKey = [...ROW_KEY, nextScope++] as const;

  private readonly order = signal<readonly string[]>([]);

  private readonly swaps = signal(0);

  private readonly changed = new Subject<WorkPackageResource>();

  private listedIds = new Set<string>();

  private replacing = false;

  private destroyed = false;
  private generation = 0;

  /** The rows of the current list response, in the order given. */
  readonly ordered:Signal<readonly WorkPackageResource[]> = computed(() => {
    this.swaps();
    return this.order().map((id) => this.row(id)!);
  });

  /** Emits a row each time a different instance is stored for its id, but not for the rows of {@link replace}. */
  readonly changes$:Observable<WorkPackageResource> = this.changed.asObservable();

  constructor() {
    // Nothing observes row entries, so without this they would be collected after the client's default time.
    this.queryClient.setQueryDefaults(ROW_KEY, { gcTime: Infinity, staleTime: Infinity });

    const unsubscribe = this.queryClient.getQueryCache().subscribe((event) => {
      if (this.replacing || event.type !== 'updated' || event.action.type !== 'success') return;
      const key = event.query.queryKey as readonly unknown[];
      if (key[0] !== ROW_KEY[0] || key[1] !== ROW_KEY[1] || key[2] !== this.scopeKey[2]) return;

      this.changed.next(event.query.state.data as WorkPackageResource);
    });

    // Temporary: saves still land in the shared cache until the table writes rows itself. Work packages outside the
    // list (ancestors, relation targets) and instances touched in place are announced without being stored.
    // https://community.openproject.org/wp/PERF-13
    const followed = this.states.workPackages.observeChange().subscribe(([id, workPackage]) => {
      if (!workPackage || this.listPopulation.active) return;

      const held = this.row(id);

      if (held && held !== workPackage) {
        this.put(workPackage);
      } else {
        this.changed.next(workPackage);
      }
    });

    inject(DestroyRef).onDestroy(() => {
      followed.unsubscribe();
      unsubscribe();
      this.changed.complete();
      this.destroyed = true;
      this.listedIds = new Set();
      this.order.set([]);
      this.queryClient.removeQueries({ queryKey: this.scopeKey });
    });
  }

  /** Drops every row this source holds, then stores `rows` in the given order. */
  replace(rows:readonly WorkPackageResource[]):void {
    // A response may still arrive after the table is gone, when nothing would remove its rows anymore.
    if (this.destroyed) return;

    const ids = rows.map((row) => row.id!);
    this.replacing = true;
    try {
      this.queryClient.removeQueries({ queryKey: this.scopeKey });
      rows.forEach((row, index) => this.queryClient.setQueryData(this.keyOf(ids[index]), row));
    } finally {
      this.replacing = false;
    }
    this.generation += 1;
    this.listedIds = new Set(ids);
    this.order.set(ids);
  }

  /** Stores one row. The order is unchanged; a listed row gets its instance swapped in place. */
  put(row:WorkPackageResource):void {
    const id = row.id!;
    if (this.destroyed || this.row(id) === row) return;

    if (this.listedIds.has(id)) this.swaps.update((count) => count + 1);
    this.queryClient.setQueryData(this.keyOf(id), row);
  }

  /**
   * Loads work packages the list response does not contain, such as ancestors and relation targets,
   * and holds them until the next list response.
   */
  async loadAdditional(ids:string[], timestamps?:string[]):Promise<void> {
    const workPackages = this.injector.get(ApiV3Service).work_packages;
    const generation = this.generation;

    await workPackages.loadAll(ids, timestamps, (loaded) => {
      if (this.destroyed) return;

      if (generation === this.generation) {
        loaded.filter((row) => !this.listedIds.has(row.id!)).forEach((row) => this.put(row));
      }
      workPackages.cache.updateWorkPackageList(loaded);
    });
  }

  row(id:string):WorkPackageResource|undefined {
    return this.queryClient.getQueryData<WorkPackageResource>(this.keyOf(id));
  }

  private keyOf(id:string) {
    return [...this.scopeKey, id] as const;
  }
}
