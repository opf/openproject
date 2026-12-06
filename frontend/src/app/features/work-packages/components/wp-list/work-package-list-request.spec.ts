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

import { TestBed } from '@angular/core/testing';
import { hashKey } from '@tanstack/angular-query';
import { States } from 'core-app/core/states/states.service';
import { PathHelperService } from 'core-app/core/path-helper/path-helper.service';
import { ApiV3Service } from 'core-app/core/apiv3/api-v3.service';
import { default_excludes } from 'core-app/core/apiv3/endpoints/queries/apiv3-query-paths';
import { WorkPackageListRequest } from './work-package-list-request';

describe('WorkPackageListRequest', () => {
  let apiV3:ApiV3Service;

  beforeEach(() => {
    TestBed.configureTestingModule({ providers: [States, PathHelperService, ApiV3Service] });
    apiV3 = TestBed.inject(ApiV3Service);
  });

  it('addresses a saved query by its id, whatever the project', () => {
    const request = WorkPackageListRequest.for(apiV3, {}, '5', 'demo');

    expect(request.href).toBe('/api/v3/queries/5');
  });

  it('addresses the default query of a project', () => {
    const request = WorkPackageListRequest.for(apiV3, {}, null, 'demo');

    expect(request.href).toBe('/api/v3/projects/demo/queries/default');
  });

  it('addresses the global default query', () => {
    const request = WorkPackageListRequest.for(apiV3, {});

    expect(request.href).toBe('/api/v3/queries/default');
  });

  it('asks for the default excludes', () => {
    const request = WorkPackageListRequest.for(apiV3, { pageSize: 20 });

    expect(request.params).toEqual({ pageSize: 20, exclude: default_excludes.join(',') });
  });

  it('keeps its params and key when the given params change afterwards', () => {
    const params = { pageSize: 20, filters: [{ status: { operator: 'o', values: [] as string[] } }] };
    const request = WorkPackageListRequest.for(apiV3, params);
    const hash = hashKey(request.queryKey);

    params.pageSize = 50;
    params.filters[0].status.values.push('1');

    expect(request.params.pageSize).toBe(20);
    expect(hashKey(request.queryKey)).toBe(hash);
  });

  it('has the same key for the same params in another order', () => {
    const first = WorkPackageListRequest.for(apiV3, { pageSize: 20, offset: 2 });
    const second = WorkPackageListRequest.for(apiV3, { offset: 2, pageSize: 20 });

    expect(hashKey(first.queryKey)).toBe(hashKey(second.queryKey));
  });

  it('has another key for another address', () => {
    const first = WorkPackageListRequest.for(apiV3, { pageSize: 20 }, '5');
    const second = WorkPackageListRequest.for(apiV3, { pageSize: 20 }, '6');

    expect(hashKey(first.queryKey)).not.toBe(hashKey(second.queryKey));
  });
});
