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

import { DestroyRef, inject, Injectable, Signal, signal } from '@angular/core';
import { QueryClient } from '@tanstack/angular-query';
import { Observable, Subject } from 'rxjs';
import { WorkPackageResource } from 'core-app/features/hal/resources/work-package-resource';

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

  private readonly scopeKey = [...ROW_KEY, nextScope++] as const;

  private readonly listed = signal<readonly WorkPackageResource[]>([]);

  private readonly changed = new Subject<WorkPackageResource>();

  private replacing = false;

  /** The rows of the current list response, in the order given. */
  readonly ordered:Signal<readonly WorkPackageResource[]> = this.listed.asReadonly();

  /** Emits a row each time {@link put} stores a different instance for its id. Not emitted by {@link replace}. */
  readonly changes$:Observable<WorkPackageResource> = this.changed.asObservable();

  constructor() {
    // Nothing observes row entries, so without this they would be collected after the client's default time.
    this.queryClient.setQueryDefaults(ROW_KEY, { gcTime: Infinity, staleTime: Infinity });

    const unsubscribe = this.queryClient.getQueryCache().subscribe((event) => {
      if (this.replacing || event.type !== 'updated' || event.action.type !== 'success') return;
      const key = event.query.queryKey as readonly unknown[];
      if (key[1] !== ROW_KEY[1] || key[2] !== this.scopeKey[2]) return;

      this.changed.next(event.query.state.data as WorkPackageResource);
    });

    inject(DestroyRef).onDestroy(() => {
      unsubscribe();
      this.changed.complete();
      this.queryClient.removeQueries({ queryKey: this.scopeKey });
    });
  }

  /** Drops every row this source holds, then stores `rows` in the given order. */
  replace(rows:readonly WorkPackageResource[]):void {
    this.replacing = true;
    try {
      this.queryClient.removeQueries({ queryKey: this.scopeKey });
      rows.forEach((row) => this.queryClient.setQueryData(this.keyOf(row.id!), row));
    } finally {
      this.replacing = false;
    }
    this.listed.set([...rows]);
  }

  /** Stores one row. The order is unchanged; a listed row gets its instance swapped in place. */
  put(row:WorkPackageResource):void {
    const id = row.id!;
    if (this.row(id) === row) return;

    if (this.listed().some((listed) => listed.id === id)) {
      this.listed.update((rows) => rows.map((listed) => (listed.id === id ? row : listed)));
    }
    this.queryClient.setQueryData(this.keyOf(id), row);
  }

  row(id:string):WorkPackageResource|undefined {
    return this.queryClient.getQueryData<WorkPackageResource>(this.keyOf(id));
  }

  private keyOf(id:string) {
    return [...this.scopeKey, id] as const;
  }
}
