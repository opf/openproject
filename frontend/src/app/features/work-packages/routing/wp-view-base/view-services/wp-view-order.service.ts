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

import { sortBy } from 'lodash-es';
import { Injectable, inject } from '@angular/core';
import { InputState } from '@openproject/reactivestates';
import { PathHelperService } from 'core-app/core/path-helper/path-helper.service';
import { WorkPackageResource } from 'core-app/features/hal/resources/work-package-resource';
import { QueryResource } from 'core-app/features/hal/resources/query-resource';
import isPersistedResource from 'core-app/features/hal/helpers/is-persisted-resource';
import { MAX_ORDER, buildDelta, buildMoveDelta, buildOrderDelta } from 'core-app/shared/helpers/drag-and-drop/reorder-delta-builder';
import { WorkPackageViewSortByService } from 'core-app/features/work-packages/routing/wp-view-base/view-services/wp-view-sort-by.service';
import { ApiV3Service } from 'core-app/core/apiv3/api-v3.service';
import { ApiV3QueryOrder, QueryOrder } from 'core-app/core/apiv3/endpoints/queries/apiv3-query-order';
import { WorkPackageRowSource } from 'core-app/features/work-packages/components/wp-fast-table/rows/work-package-row-source';
import { WorkPackageQueryStateService } from './wp-view-base.service';
import { firstValueFrom } from 'rxjs';

export interface PreparedQueryOrder {
  readonly order:readonly string[];
  persist():Promise<void>;
}

@Injectable()
export class WorkPackageViewOrderService extends WorkPackageQueryStateService<QueryOrder> {
  protected readonly apiV3Service = inject(ApiV3Service);
  protected readonly rowSource = inject(WorkPackageRowSource);
  protected readonly wpTableSortBy = inject(WorkPackageViewSortByService);
  protected readonly pathHelper = inject(PathHelperService);

  private positionsOwner?:QueryResource;

  private readonly pendingPositions = new WeakMap<QueryResource, Promise<QueryOrder>>();

  public initialize(query:QueryResource):void {
    // Take over our current value if the query is not saved
    if (!isPersistedResource(query) && this.positions.hasValue()) {
      this.applyToQuery(query);
    }

    if (this.wpTableSortBy.isManualSortingMode) {
      void this.withLoadedPositions().catch((error:unknown) => console.error('Query order initialization failed', error));
    }
  }

  /**
   * Move an item in the list
   *
   * Rejects an index it cannot honor before touching `order`: a negative
   * `fromIndex` or `toIndex` would splice from the END of the list, silently
   * displacing an unrelated work package and persisting a position for it.
   */
  public async move(order:string[], wpId:string, toIndex:number):Promise<string[]> {
    const fromIndex = this.validateMove(order, wpId, toIndex);

    order.splice(fromIndex, 1);
    order.splice(toIndex, 0, wpId);

    await this.assignPosition(order, wpId, toIndex, fromIndex);

    return order;
  }

  /**
   * Pull an item from the rendered list
   */
  public remove(order:string[], wpId:string):string[] {
    const filteredOrder = this.filterOrder(order, wpId);
    void this.update({ [wpId]: -1 });
    return filteredOrder;
  }

  /**
   * Pull an item from the rendered list and await the update
   */
  public async removePersisted(order:string[], wpId:string, query = this.currentQuery):Promise<string[]> {
    const filteredOrder = this.filterOrder(order, wpId);
    await this.update({ [wpId]: -1 }, query);
    return filteredOrder;
  }

  /**
   * Add an item to the list
   */
  public async add(order:string[], wpId:string, toIndex = -1, query = this.currentQuery):Promise<string[]> {
    if (toIndex === -1) {
      order.push(wpId);
      toIndex = order.length - 1;
    } else {
      order.splice(toIndex, 0, wpId);
    }

    await this.assignPosition(order, wpId, toIndex, null, query);

    return order;
  }

  public get applicable() {
    return isPersistedResource(this.currentQuery);
  }

  protected get currentQuery():QueryResource {
    return this.querySpace.query.value!;
  }

  /**
   * Assign a position for the given work package and its index given the current order
   * @param order Current order the work package was inserted to
   * @param wpId The work package ID that was moved
   * @param toIndex The id of the work package in order
   */
  protected async assignPosition(
    order:string[], wpId:string, toIndex:number, fromIndex:number|null, query = this.currentQuery,
  ) {
    const positions = await this.positionsFor(query);
    const delta = buildDelta(order, positions, wpId, toIndex, fromIndex);

    await this.update(delta, query);
  }

  protected get positions():InputState<QueryOrder> {
    return this.updatesState;
  }

  /**
   * Update the order state
   */
  // eslint-disable-next-line @typescript-eslint/no-misused-promises
  public async update(delta:QueryOrder, query = this.currentQuery) {
    if (this.currentQuery === query && (!isPersistedResource(query) || this.positionsOwner === query)) {
      const current = this.positions.getValueOr({});
      this.positions.putValue({ ...current, ...delta });
    }

    // Push the update if the query is saved
    if (isPersistedResource(query)) {
      await this.persistOrder(query, delta, this.apiV3Service.queries.id(query).order);
    }

    if (this.currentQuery === query) {
      if (!isPersistedResource(query) || this.positionsOwner === query) this.applyToQuery(query);
      this.querySpace.query.putValue(query);
    }
  }

  private async persistOrder(query:QueryResource, delta:QueryOrder, endpoint:ApiV3QueryOrder):Promise<void> {
    const { previousUpdatedAt, t } = await endpoint.update(delta);

    // An intervening write leaves this list stale until it receives fresh query results.
    if (previousUpdatedAt && query.updatedAt === previousUpdatedAt) {
      query.updatedAt = t;
    }
  }

  /**
   * Initialize (or load if persisted) the order for the query space
   */
  public withLoadedPositions():Promise<QueryOrder> {
    const query = this.currentQuery;
    if (isPersistedResource(query)) return this.positionsFor(query);
    if (this.positions.isPristine()) this.positions.putValue({});
    return firstValueFrom(this.positions.values$());
  }

  public positionsFor(query:QueryResource):Promise<QueryOrder> {
    const positionsState = this.positions;
    const isCurrent = this.querySpace.query.value === query;
    if (!isPersistedResource(query)) {
      return Promise.resolve({
        ...query.orderedWorkPackages as QueryOrder,
        ...(isCurrent ? positionsState.getValueOr({}) : {}),
      });
    }

    const { value } = positionsState;
    if (isCurrent && this.positionsOwner === query && value && Object.keys(value).length > 0 && !positionsState.isValueOlderThan(60000)) {
      return Promise.resolve({ ...value });
    }

    const existing = this.pendingPositions.get(query);
    if (existing) return existing.then((positions) => ({ ...positions }));
    const endpoint = this.apiV3Service.queries.id(query);
    if (isCurrent) {
      this.positionsOwner = query;
      positionsState.clear('Clearing old positions value');
    }
    const beforeLoad = positionsState.value;
    const loading = endpoint.order.get().then((positions) => {
      if (this.querySpace.query.value === query && positionsState.value === beforeLoad) {
        positionsState.putValue({ ...positions });
      }
      return positions;
    }).finally(() => this.pendingPositions.delete(query));
    this.pendingPositions.set(query, loading);
    return loading.then((positions) => ({ ...positions }));
  }

  public async prepareMove(
    query:QueryResource,
    order:readonly string[],
    wpId:string,
    toIndex:number,
    isCurrent:() => boolean,
  ):Promise<PreparedQueryOrder> {
    const fromIndex = this.validateMove(order, wpId, toIndex);
    const reordered = [...order];
    reordered.splice(fromIndex, 1);
    reordered.splice(toIndex, 0, wpId);
    return this.prepareOrder(query, reordered, isCurrent, (positions) => buildMoveDelta(reordered, positions, wpId, toIndex, fromIndex));
  }

  private validateMove(order:readonly string[], wpId:string, toIndex:number):number {
    const fromIndex = order.findIndex((id) => id === wpId);
    if (fromIndex === -1) {
      throw new Error(`Cannot move work package ${wpId}: not in the current order.`);
    }
    if (!Number.isInteger(toIndex) || toIndex < 0 || toIndex >= order.length) {
      throw new Error(`Cannot move work package ${wpId} to index ${toIndex}: out of bounds.`);
    }
    return fromIndex;
  }

  public async prepareAdd(
    query:QueryResource,
    order:readonly string[],
    wpId:string,
    isCurrent:() => boolean,
    toIndex = -1,
  ):Promise<PreparedQueryOrder> {
    const index = toIndex === -1 ? order.length : toIndex;
    if (!Number.isInteger(index) || index < 0 || index > order.length) {
      throw new Error(`Cannot add work package ${wpId} to index ${index}: out of bounds.`);
    }
    const reordered = [...order];
    reordered.splice(index, 0, wpId);
    return this.prepareOrder(query, reordered, isCurrent, (positions) => buildMoveDelta(reordered, positions, wpId, index, null));
  }

  public async prepareBlockMove(
    query:QueryResource,
    order:readonly string[],
    block:readonly string[],
    target:number,
    isCurrent:() => boolean,
  ):Promise<PreparedQueryOrder> {
    const selected = new Set(block);
    const members = order.filter((id) => selected.has(id));
    const reordered = order.filter((id) => !selected.has(id));
    if (members.length < 2 || members.length !== block.length || !Number.isInteger(target) || target < 0 || target > reordered.length) {
      throw new Error('Invalid selection or target for a block move.');
    }
    reordered.splice(target, 0, ...members);
    return this.prepareOrder(query, reordered, isCurrent, (positions) => buildOrderDelta(reordered, positions));
  }

  private async prepareOrder(
    query:QueryResource,
    reordered:string[],
    isCurrent:() => boolean,
    deltaFor:(positions:QueryOrder) => QueryOrder,
  ):Promise<PreparedQueryOrder> {
    const endpoint = isPersistedResource(query) ? this.apiV3Service.queries.id(query).order : undefined;
    const querySpace = this.querySpace;
    const positionsState = this.positions;
    let positions = await this.positionsFor(query);
    let delta = deltaFor(positions);
    const ranksOthers = Object.keys(delta).some((id) => !reordered.includes(id));
    if (endpoint && ranksOthers) {
      positions = await endpoint.get();
      if (isCurrent() && querySpace.query.value === query) positionsState.putValue({ ...positions });
      delta = deltaFor(positions);
    }
    const updatedPositions = { ...positions, ...delta };
    return {
      order: reordered,
      persist: async () => {
        if (endpoint) {
          await this.persistOrder(query, delta, endpoint);
        }
        query.orderedWorkPackages = updatedPositions;
        if (isCurrent() && querySpace.query.value === query) {
          this.positionsOwner = query;
          positionsState.putValue(updatedPositions);
          querySpace.query.putValue(query);
        }
      },
    };
  }

  public valueFromQuery(_query:QueryResource) {
    return undefined;
  }

  /**
   * Return ordered work packages
   */
  orderedWorkPackages():WorkPackageResource[] {
    const upstreamOrder = this.querySpace
      .results
      .value!
      .elements
      .map((wp) => this.rowSource.row(wp.id!) ?? wp);

    if (isPersistedResource(this.currentQuery) || this.positions.isPristine()) {
      return upstreamOrder;
    }
    const positions = this.positions.value!;
    return sortBy(upstreamOrder, (wp) => {
      const pos = positions[wp.id!];
      return pos ?? MAX_ORDER;
    });
  }

  applyToQuery(query:QueryResource):boolean {
    query.orderedWorkPackages = this.positions.getValueOr({});
    return false;
  }

  hasChanged(_query:QueryResource):boolean {
    return false;
  }

  /**
   * Filter a work package from the order array
   */
  private filterOrder(order:string[], wpId:string):string[] {
    return order.filter((id) => id !== wpId);
  }
}
