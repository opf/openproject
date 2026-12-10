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

import { createEnvironmentInjector, EnvironmentInjector } from '@angular/core';
import { TestBed } from '@angular/core/testing';
import { QueryClient } from '@tanstack/angular-query';
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import { ApiV3Service } from 'core-app/core/apiv3/api-v3.service';
import { States } from 'core-app/core/states/states.service';
import { WorkPackageResource } from 'core-app/features/hal/resources/work-package-resource';
import { WorkPackageListPopulation } from './work-package-list-population';
import { WorkPackageRowSource } from './work-package-row-source';

function row(id:string, subject = `Subject ${id}`):WorkPackageResource {
  return { id, subject } as WorkPackageResource;
}

describe('WorkPackageRowSource', () => {
  let scopes:EnvironmentInjector[];
  let loadAll:ReturnType<typeof vi.fn>;
  let updateWorkPackageList:ReturnType<typeof vi.fn>;

  function buildSource():{ source:WorkPackageRowSource, scope:EnvironmentInjector, changes:WorkPackageResource[] } {
    const scope = createEnvironmentInjector([WorkPackageRowSource], TestBed.inject(EnvironmentInjector));
    scopes.push(scope);
    const source = scope.get(WorkPackageRowSource);
    const changes:WorkPackageResource[] = [];
    source.changes$.subscribe((changed) => changes.push(changed));
    return { source, scope, changes };
  }

  beforeEach(() => {
    loadAll = vi.fn();
    updateWorkPackageList = vi.fn();
    TestBed.configureTestingModule({
      providers: [
        States,
        { provide: ApiV3Service, useValue: { work_packages: { loadAll, cache: { updateWorkPackageList } } } },
      ],
    });
    scopes = [];
  });

  afterEach(() => {
    scopes.filter((scope) => !scope.destroyed).forEach((scope) => scope.destroy());
    vi.useRealTimers();
  });

  it('holds the rows of a list in the order given', () => {
    const { source } = buildSource();
    const rows = [row('2'), row('1'), row('3')];

    source.replace(rows);

    expect(source.ordered()).toEqual(rows);
    rows.forEach((listed) => expect(source.row(listed.id!)).toBe(listed));
  });

  it('drops rows that the next list no longer contains', () => {
    const { source } = buildSource();
    source.replace([row('1'), row('2')]);

    const next = [row('2'), row('3')];
    source.replace(next);

    expect(source.row('1')).toBeUndefined();
    expect(source.ordered()).toEqual(next);
  });

  it('does not announce the rows of a new list as changes', () => {
    const { source, changes } = buildSource();

    source.replace([row('1')]);
    source.replace([row('1', 'Renamed')]);

    expect(changes).toEqual([]);
  });

  it('swaps a listed row in place and announces it before returning', () => {
    const { source, changes } = buildSource();
    const first = row('1');
    const second = row('2');
    source.replace([first, second]);

    const renamed = row('2', 'Renamed');
    source.put(renamed);

    expect(changes).toEqual([renamed]);
    expect(source.row('2')).toBe(renamed);
    expect(source.ordered()).toEqual([first, renamed]);
    expect(source.ordered()[1]).toBe(renamed);
  });

  it('stays silent when the same instance is put again', () => {
    const { source, changes } = buildSource();
    const listed = row('1');
    source.replace([listed]);

    source.put(listed);

    expect(changes).toEqual([]);
  });

  it('keeps a row that is not part of the list without listing it', () => {
    const { source, changes } = buildSource();
    const listed = row('1');
    source.replace([listed]);

    const ancestor = row('7');
    source.put(ancestor);

    expect(source.row('7')).toBe(ancestor);
    expect(source.ordered()).toEqual([listed]);
    expect(changes).toEqual([ancestor]);
  });

  it('keeps rows apart between two tables showing the same work package', () => {
    const one = buildSource();
    const other = buildSource();
    const listed = row('1');
    one.source.replace([listed]);
    other.source.replace([listed]);

    const renamed = row('1', 'Renamed');
    one.source.put(renamed);

    expect(other.source.row('1')).toBe(listed);
    expect(other.changes).toEqual([]);
    expect(one.changes).toEqual([renamed]);
  });

  it('follows work packages stored in the shared cache', () => {
    const { source, changes } = buildSource();
    const listed = row('1');
    source.replace([listed]);

    const saved = row('1', 'Saved');
    TestBed.inject(States).workPackages.get('1').putValue(saved);

    expect(source.row('1')).toBe(saved);
    expect(changes).toEqual([saved]);
  });

  it('announces a work package outside the list without storing it', () => {
    const { source, changes } = buildSource();
    source.replace([row('1')]);

    const ancestor = row('7');
    TestBed.inject(States).workPackages.get('7').putValue(ancestor);

    expect(changes).toEqual([ancestor]);
    expect(source.row('7')).toBeUndefined();
  });

  it('announces a listed work package that the shared cache touches in place', () => {
    const { source, changes } = buildSource();
    const listed = row('1');
    source.replace([listed]);

    TestBed.inject(States).workPackages.get('1').putValue(listed);

    expect(changes).toEqual([listed]);
  });

  it('keeps its row when the shared cache entry is cleared', () => {
    const { source, changes } = buildSource();
    const listed = row('1');
    source.replace([listed]);
    const state = TestBed.inject(States).workPackages.get('1');
    state.putValue(listed);
    changes.length = 0;

    state.clear();

    expect(source.row('1')).toBe(listed);
    expect(changes).toEqual([]);
  });

  it('keeps its own row when another table\'s list response reaches the shared cache', () => {
    const one = buildSource();
    const other = buildSource();
    const own = row('1', 'With baseline');
    const foreign = row('1', 'Without baseline');
    one.source.replace([own]);
    other.source.replace([foreign]);

    TestBed.inject(WorkPackageListPopulation).run(() => {
      TestBed.inject(States).workPackages.get('1').putValue(foreign);
    });

    expect(one.source.row('1')).toBe(own);
    expect(one.source.ordered()).toEqual([own]);
    expect(one.changes).toEqual([]);
  });

  it('follows the shared cache again once a list response has been copied', () => {
    const { source, changes } = buildSource();
    source.replace([row('1')]);
    TestBed.inject(WorkPackageListPopulation).run(() => undefined);

    const saved = row('1', 'Saved');
    TestBed.inject(States).workPackages.get('1').putValue(saved);

    expect(changes).toEqual([saved]);
  });

  it('stores nothing once its table is gone', () => {
    const { source, scope } = buildSource();
    source.replace([row('1')]);

    scope.destroy();
    source.replace([row('1'), row('2')]);
    source.put(row('3'));

    const remaining = TestBed.inject(QueryClient)
      .getQueryCache()
      .findAll({ queryKey: ['work-packages', 'table-row'] });
    expect(remaining).toEqual([]);
    expect(source.ordered()).toEqual([]);
  });

  it('reads each listed id once when many rows are swapped', () => {
    const { source } = buildSource();
    let reads = 0;
    const counted = (id:string, subject:string) => ({ subject, get id() { reads += 1; return id; } }) as WorkPackageResource;
    const ids = Array.from({ length: 50 }, (_, index) => `${index + 1}`);
    source.replace(ids.map((id) => counted(id, 'Listed')));
    reads = 0;

    ids.forEach((id) => source.put(counted(id, 'Swapped')));

    expect(reads).toBeLessThanOrEqual(ids.length * 2);
    expect(source.ordered().map((listed) => listed.subject)).toEqual(ids.map(() => 'Swapped'));
  });

  it('keeps rows that nothing observes beyond the garbage collection time', () => {
    vi.useFakeTimers();
    const { source } = buildSource();
    const listed = row('1');
    source.replace([listed]);

    vi.advanceTimersByTime(120_000);

    expect(source.row('1')).toBe(listed);
  });

  it('removes its rows from the query cache when its table goes away', () => {
    const { source, scope } = buildSource();
    const other = buildSource();
    source.replace([row('1'), row('2')]);
    other.source.replace([row('1')]);

    scope.destroy();

    const remaining = TestBed.inject(QueryClient)
      .getQueryCache()
      .findAll({ queryKey: ['work-packages', 'table-row'] });
    expect(remaining.map((query) => query.state.data)).toEqual([other.source.row('1')]);
  });

  describe('work packages outside the list', () => {
    type Loaded = (rows:WorkPackageResource[]) => void;
    const loading = (...batches:WorkPackageResource[][]) => {
      loadAll.mockImplementation((_ids:string[], _timestamps:string[]|undefined, onLoaded:Loaded) => {
        batches.forEach(onLoaded);
        return Promise.resolve();
      });
    };

    it('loads them, holds them and announces them without listing them', async () => {
      const { source, changes } = buildSource();
      const listed = [row('1')];
      const ancestor = row('7');
      source.replace(listed);
      loading([ancestor]);

      await source.loadAdditional(['7'], ['PT0S']);

      expect(loadAll).toHaveBeenCalledExactlyOnceWith(['7'], ['PT0S'], expect.any(Function));
      expect(source.row('7')).toBe(ancestor);
      expect(source.ordered()).toEqual(listed);
      expect(changes).toEqual([ancestor]);
    });

    it('passes every batch on to the shared cache', async () => {
      const { source } = buildSource();
      const ancestor = row('7');
      const current = row('8');
      loading([ancestor], [current]);

      await source.loadAdditional(['7', '8']);

      expect(updateWorkPackageList.mock.calls).toEqual([[[ancestor]], [[current]]]);
      expect(source.row('8')).toBe(current);
    });

    it('keeps the row of the list when a listed work package is loaded again', async () => {
      const { source, changes } = buildSource();
      const listed = row('1');
      const reloaded = row('1');
      source.replace([listed]);
      loading([reloaded]);

      await source.loadAdditional(['1']);

      expect(source.row('1')).toBe(listed);
      expect(changes).toEqual([]);
      expect(updateWorkPackageList).toHaveBeenCalledExactlyOnceWith([reloaded]);
    });

    it('holds nothing that arrives for an earlier list', async () => {
      const { source, changes } = buildSource();
      let arrive!:Loaded;
      loadAll.mockImplementation((_ids:string[], _timestamps:string[]|undefined, onLoaded:Loaded) => {
        arrive = onLoaded;
        return Promise.resolve();
      });
      source.replace([row('1')]);
      await source.loadAdditional(['7']);
      const next = row('2');
      source.replace([next]);

      arrive([row('7'), row('2')]);

      expect(source.row('7')).toBeUndefined();
      expect(source.row('2')).toBe(next);
      expect(changes).toEqual([]);
      expect(updateWorkPackageList).toHaveBeenCalledOnce();
    });

    it('follows a newer instance of one of them from the shared cache', async () => {
      const { source, changes } = buildSource();
      loading([row('7')]);
      await source.loadAdditional(['7']);
      const newer = row('7', 'Edited');

      TestBed.inject(States).workPackages.get('7').putValue(newer);

      expect(source.row('7')).toBe(newer);
      expect(changes.at(-1)).toBe(newer);
    });

    it('drops them with the next list', async () => {
      const { source } = buildSource();
      loading([row('7')]);
      await source.loadAdditional(['7']);

      source.replace([row('1')]);

      expect(source.row('7')).toBeUndefined();
    });

    it('stores nothing when they arrive after its table is gone', async () => {
      const { source, scope } = buildSource();
      let arrive!:Loaded;
      loadAll.mockImplementation((_ids:string[], _timestamps:string[]|undefined, onLoaded:Loaded) => {
        arrive = onLoaded;
        return Promise.resolve();
      });
      await source.loadAdditional(['7']);

      scope.destroy();
      arrive([row('7')]);

      expect(source.row('7')).toBeUndefined();
      expect(updateWorkPackageList).not.toHaveBeenCalled();
    });

    it('fails when they cannot be loaded', async () => {
      const { source } = buildSource();
      loadAll.mockRejectedValue(new Error('unavailable'));

      await expect(source.loadAdditional(['7'])).rejects.toThrow('unavailable');
    });
  });
});
