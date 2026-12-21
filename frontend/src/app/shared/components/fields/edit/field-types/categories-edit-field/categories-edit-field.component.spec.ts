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

import type { Mock, MockInstance } from 'vitest';
import { HalResource } from 'core-app/features/hal/resources/hal-resource';
import { WorkPackageChangeset } from 'core-app/features/work-packages/components/wp-edit/work-package-changeset';
import { CategoriesEditFieldComponent } from './categories-edit-field.component';
import { CategoryAssigneeOutcome } from './category-assignee-conflict.service';

describe('CategoriesEditFieldComponent assignee resolution', () => {
  const ann = { href: '/api/v3/users/1' };
  const category = (id:string, defaultAssignee:{ href:string }|null = ann) => (
    { href: `/api/v3/categories/${id}`, defaultAssignee } as unknown as HalResource
  );

  let resolve:Mock<(...args:unknown[]) => Promise<CategoryAssigneeOutcome>>;
  let markSettled:MockInstance;
  let setValue:MockInstance;
  let field:CategoriesEditFieldComponent;
  let change:WorkPackageChangeset;
  let resource:Record<string, unknown>;

  const internals = () => field as unknown as {
    resolveAssignee:(added:HalResource[]) => Promise<void>;
    resolveOnSubmit:() => Promise<void>;
    generation:number;
  };

  beforeEach(() => {
    resolve = vi.fn<(...args:unknown[]) => Promise<CategoryAssigneeOutcome>>();
    change = Object.create(WorkPackageChangeset.prototype) as WorkPackageChangeset;
    Object.assign(change, { _pristineResource: { id: 'new', categories: [] }, isWritable: () => true });
    markSettled = vi.spyOn(change, 'markAssigneeSettled');
    setValue = vi.spyOn(change, 'setValue').mockImplementation(() => undefined);
    vi.spyOn(change, 'push').mockImplementation(() => undefined);

    const options = [category('1'), category('2', { href: '/api/v3/users/2' })];
    resource = { categories: [options[0]], assignee: null, project: { href: '/api/v3/projects/5' } };
    field = Object.create(CategoriesEditFieldComponent.prototype) as CategoriesEditFieldComponent;
    Object.assign(field, {
      change,
      resource,
      name: 'categories',
      availableOptions: options,
      conflicts: { resolve },
      generation: 0,
      submitKey: '',
      submitRun: Promise.resolve(),
      componentDestroyed: false,
    });
  });

  afterEach(() => vi.restoreAllMocks());

  it('writes the assigned user and marks the assignee settled', async () => {
    const assignee = { id: '1', name: 'Ann', href: ann.href };
    resolve.mockResolvedValue({ action: 'assign', assignee } satisfies CategoryAssigneeOutcome);

    await internals().resolveAssignee([category('1')]);

    expect(setValue).toHaveBeenCalledWith('assignee', assignee);
    expect(markSettled).toHaveBeenCalled();
  });

  it('still marks the assignee settled, without writing, when the answer arrives stale', async () => {
    resolve.mockImplementation(() => {
      internals().generation += 1;
      return Promise.resolve({ action: 'keep' } satisfies CategoryAssigneeOutcome);
    });

    await internals().resolveAssignee([category('1')]);

    expect(setValue).not.toHaveBeenCalled();
    expect(markSettled).toHaveBeenCalled();
  });

  it('does not mark the assignee settled for a none outcome', async () => {
    resolve.mockResolvedValue({ action: 'none' } satisfies CategoryAssigneeOutcome);

    await internals().resolveAssignee([category('1')]);

    expect(markSettled).not.toHaveBeenCalled();
  });

  describe('on submit of an existing work package', () => {
    beforeEach(() => {
      Object.assign(change, { _pristineResource: { id: '7', categories: [] } });
      resolve.mockResolvedValue({ action: 'keep' } satisfies CategoryAssigneeOutcome);
    });

    it('resolves once for the same selection and assignee, also while the first run is pending', async () => {
      await Promise.all([internals().resolveOnSubmit(), internals().resolveOnSubmit()]);
      await internals().resolveOnSubmit();

      expect(resolve).toHaveBeenCalledTimes(1);
    });

    it('resolves again after the assignee changed', async () => {
      await internals().resolveOnSubmit();
      resource.assignee = { href: '/api/v3/users/9' };
      await internals().resolveOnSubmit();

      expect(resolve).toHaveBeenCalledTimes(2);
    });
  });
});
