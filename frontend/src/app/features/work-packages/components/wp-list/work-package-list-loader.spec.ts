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
import { provideHttpClient } from '@angular/common/http';
import { HttpTestingController, provideHttpClientTesting, TestRequest } from '@angular/common/http/testing';
import { QueryClient } from '@tanstack/angular-query';
import { firstValueFrom } from 'rxjs';
import { ApiV3Service } from 'core-app/core/apiv3/api-v3.service';
import { I18nService } from 'core-app/core/i18n/i18n.service';
import { PathHelperService } from 'core-app/core/path-helper/path-helper.service';
import { States } from 'core-app/core/states/states.service';
import { OpenprojectHalModule } from 'core-app/features/hal/openproject-hal.module';
import { QueryResource } from 'core-app/features/hal/resources/query-resource';
import { HalError } from 'core-app/features/hal/services/hal-error';
import { WorkPackageListLoader } from './work-package-list-loader';
import { WorkPackageListRequest } from './work-package-list-request';

describe('WorkPackageListLoader', () => {
  let loader:WorkPackageListLoader;
  let http:HttpTestingController;
  let queryClient:QueryClient;
  let request:WorkPackageListRequest;

  const responseBody = () => ({
    _type: 'Query',
    id: 5,
    name: 'Mine',
    filters: [],
    _links: { self: { href: '/api/v3/queries/5' } },
    _embedded: {
      results: {
        _type: 'WorkPackageCollection',
        total: 2,
        count: 2,
        _links: { self: { href: '/api/v3/work_packages' } },
        _embedded: {
          elements: [
            { _type: 'WorkPackage', id: 1, subject: 'First', _links: { self: { href: '/api/v3/work_packages/1' } } },
            { _type: 'WorkPackage', id: 2, subject: 'Second', _links: { self: { href: '/api/v3/work_packages/2' } } },
          ],
        },
      },
    },
  });

  const sent = async ():Promise<TestRequest[]> => {
    await new Promise((resolve) => { setTimeout(resolve); });
    return http.match((candidate) => candidate.url === request.href);
  };

  beforeEach(() => {
    TestBed.configureTestingModule({
      imports: [OpenprojectHalModule],
      providers: [
        States,
        PathHelperService,
        ApiV3Service,
        provideHttpClient(),
        provideHttpClientTesting(),
        { provide: I18nService, useValue: { t: (key:string) => key } },
      ],
    });
    loader = TestBed.inject(WorkPackageListLoader);
    http = TestBed.inject(HttpTestingController);
    queryClient = TestBed.inject(QueryClient);
    request = WorkPackageListRequest.for(TestBed.inject(ApiV3Service), { pageSize: 20 }, '5');
  });

  afterEach(() => http.verify());

  it('emits the query built from the response, then completes', async () => {
    const loaded = firstValueFrom(loader.load(request));
    (await sent())[0].flush(JSON.stringify(responseBody()));

    const query = await loaded;

    expect(query).toBeInstanceOf(QueryResource);
    expect(query.results.elements.map((workPackage) => workPackage.id)).toEqual(['1', '2']);
  });

  it('requests the address and params of the request', async () => {
    loader.load(request).subscribe();
    const [issued] = await sent();

    expect(issued.request.url).toBe('/api/v3/queries/5');
    expect(issued.request.params.get('pageSize')).toBe('20');
    expect(issued.request.params.get('exclude')).toBe(request.params.exclude);
    issued.flush(JSON.stringify(responseBody()));
  });

  it('cancels the request when its only subscriber leaves', async () => {
    const subscription = loader.load(request).subscribe();
    const [issued] = await sent();

    subscription.unsubscribe();
    await sent();

    expect(issued.cancelled).toBe(true);
  });

  it('answers every load with a request sent after it was asked for', async () => {
    const first = firstValueFrom(loader.load(request));
    const second = firstValueFrom(loader.load(request));
    const issued = await sent();

    expect(issued).toHaveLength(2);

    issued[1].flush(JSON.stringify({ ...responseBody(), name: 'Later' }));
    issued[0].flush(JSON.stringify(responseBody()));

    expect((await second).name).toBe('Later');
    expect((await first).name).toBe('Mine');
  });

  it('keeps the request of a load when another load of the same list leaves', async () => {
    const first = firstValueFrom(loader.load(request));
    const second = loader.load(request).subscribe();
    const issued = await sent();

    second.unsubscribe();
    await sent();

    expect(issued[0].cancelled).toBe(false);
    expect(issued[1].cancelled).toBe(true);

    issued[0].flush(JSON.stringify(responseBody()));

    expect((await first).name).toBe('Mine');
  });

  it('requests anew for a load that replaces one of the same list at once', async () => {
    const replaced = loader.load(request).subscribe();
    const [abandoned] = await sent();

    replaced.unsubscribe();
    const loaded = firstValueFrom(loader.load(request));
    const [issued] = await sent();

    expect(abandoned.cancelled).toBe(true);

    issued.flush(JSON.stringify(responseBody()));

    expect((await loaded).name).toBe('Mine');
  });

  it('gives every load its own resources', async () => {
    const first = firstValueFrom(loader.load(request));
    (await sent())[0].flush(JSON.stringify(responseBody()));
    const again = firstValueFrom(loader.load(request));
    (await sent())[0].flush(JSON.stringify(responseBody()));

    const [one, other] = await Promise.all([first, again]);

    expect(one).not.toBe(other);
    expect(one.results.elements[0]).not.toBe(other.results.elements[0]);
  });

  it('keeps the cached response apart from what a consumer changes', async () => {
    const first = firstValueFrom(loader.load(request));
    (await sent())[0].flush(JSON.stringify(responseBody()));
    const query = await first;

    query.name = 'changed';
    query.results.elements.pop();

    expect(queryClient.getQueryData(request.queryKey)).toBe(JSON.stringify(responseBody()));

    const again = firstValueFrom(loader.load(request));
    (await sent())[0].flush(JSON.stringify(responseBody()));
    const fresh = await again;

    expect(fresh.name).toBe('Mine');
    expect(fresh.results.elements).toHaveLength(2);
  });

  it('passes a failed request on as a HAL error and requests again afterwards', async () => {
    const failed = firstValueFrom(loader.load(request));
    (await sent())[0].flush('{"message":"Server error"}', { status: 500, statusText: 'Internal Server Error' });

    await expect(failed).rejects.toBeInstanceOf(HalError);

    const retried = firstValueFrom(loader.load(request));
    (await sent())[0].flush(JSON.stringify(responseBody()));

    expect((await retried).name).toBe('Mine');
  });

  it('passes on an error building the query from a response', async () => {
    const loaded = firstValueFrom(loader.load(request));
    (await sent())[0].flush('{"_type":"Query","_links":{"self":{"href":"/api/v3/queries/5"}}}');

    const error = await loaded.catch((caught:unknown) => caught);

    expect(error).toBeInstanceOf(Error);
    expect(error).not.toBeInstanceOf(HalError);
  });

  it('passes a response that is not JSON on as a HAL error', async () => {
    const loaded = firstValueFrom(loader.load(request));
    (await sent())[0].flush('<html>Sign in</html>');

    const error = await loaded.catch((caught:unknown) => caught);

    expect(error).toBeInstanceOf(HalError);
    expect((error as HalError).message).toContain('/api/v3/queries/5');
  });
});
