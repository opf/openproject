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
import { firstValueFrom, Observable, of, Subject, throwError } from 'rxjs';
import { delay } from 'rxjs/operators';
import { States } from 'core-app/core/states/states.service';
import { IsolatedQuerySpace } from 'core-app/features/work-packages/directives/query-space/isolated-query-space';
import { ApiV3Service } from 'core-app/core/apiv3/api-v3.service';
import { AuthorisationService } from 'core-app/core/model-auth/model-auth.service';
import { ConfigurationService } from 'core-app/core/config/configuration.service';
import { CurrentUserService } from 'core-app/core/current-user/current-user.service';
import { I18nService } from 'core-app/core/i18n/i18n.service';
import { SubmenuService } from 'core-app/core/main-menu/submenu.service';
import { UrlParamsService } from 'core-app/core/navigation/url-params.service';
import { PaginationService } from 'core-app/shared/components/table-pagination/pagination-service';
import { ToastService } from 'core-app/shared/components/toaster/toast.service';
import { QueryFormResource } from 'core-app/features/hal/resources/query-form-resource';
import { QueryResource } from 'core-app/features/hal/resources/query-resource';
import { UrlParamsHelperService } from 'core-app/features/work-packages/components/wp-query/url-params-helper';
import {
  WorkPackageViewPaginationService,
} from 'core-app/features/work-packages/routing/wp-view-base/view-services/wp-view-pagination.service';
import { WorkPackagesQueryViewService } from 'core-app/features/work-packages/components/wp-list/wp-query-view.service';
import { WorkPackageListLoader } from './work-package-list-loader';
import { WorkPackageListRequest } from './work-package-list-request';
import { WorkPackagesListService } from './wp-list.service';
import { WorkPackageStatesInitializationService } from './wp-states-initialization.service';
import { WorkPackagesListInvalidQueryService } from './wp-list-invalid-query.service';

describe('WorkPackagesListService', () => {
  let service:WorkPackagesListService;
  let querySpace:IsolatedQuerySpace;
  let load:ReturnType<typeof vi.fn>;
  let loadWithParams:ReturnType<typeof vi.fn>;
  let find:ReturnType<typeof vi.fn>;
  let listLoad:ReturnType<typeof vi.fn>;
  let initialize:ReturnType<typeof vi.fn>;
  let restoreQuery:ReturnType<typeof vi.fn>;
  let updateStatesFromForm:ReturnType<typeof vi.fn>;
  let addError:ReturnType<typeof vi.fn>;

  const formFor = (href:string) => ({ href }) as QueryFormResource;
  const queryFor = (href:string) => ({ $links: { update: { href } } }) as unknown as QueryResource;

  const givenLoadedForm = (form:QueryFormResource, source:Observable<unknown> = of([form, {}])) => {
    load.mockReturnValueOnce(source);
  };

  beforeEach(async () => {
    load = vi.fn();
    loadWithParams = vi.fn();
    find = vi.fn();
    listLoad = vi.fn();
    initialize = vi.fn();
    restoreQuery = vi.fn();
    addError = vi.fn();
    updateStatesFromForm = vi.fn((_query:QueryResource, form:QueryFormResource) => {
      querySpace?.queryForm.putValue(form);
    });

    const queriesStub = {
      find,
      form: { load, loadWithParams },
      id: (id:string) => ({ path: `/api/v3/queries/${id}` }),
      default: { path: '/api/v3/queries/default' },
    };
    const apiV3ServiceStub = {
      queries: queriesStub,
      withOptionalProject: (project?:string|null) => (project
        ? { queries: { default: { path: `/api/v3/projects/${project}/queries/default` } } }
        : apiV3ServiceStub),
    };
    const wpStatesInitializationStub = {
      initialize,
      updateStatesFromForm,
    };

    await TestBed.configureTestingModule({
      providers: [
        States,
        IsolatedQuerySpace,
        { provide: ApiV3Service, useValue: apiV3ServiceStub },
        { provide: WorkPackageStatesInitializationService, useValue: wpStatesInitializationStub },
        { provide: AuthorisationService, useValue: {} },
        { provide: ConfigurationService, useValue: {} },
        { provide: CurrentUserService, useValue: {} },
        { provide: I18nService, useValue: { t: (key:string) => key } },
        { provide: PaginationService, useValue: {} },
        { provide: SubmenuService, useValue: {} },
        { provide: ToastService, useValue: { addError } },
        {
          provide: UrlParamsHelperService,
          useValue: {
            buildV3GetQueryFromJsonParams: () => ({ pageSize: 20 }),
            buildV3GetQueryFromQueryResource: (_query:QueryResource, additional:object) => ({ pageSize: 20, ...additional }),
          },
        },
        { provide: WorkPackageListLoader, useValue: { load: listLoad } },
        { provide: UrlParamsService, useValue: {} },
        { provide: WorkPackageViewPaginationService, useValue: {} },
        { provide: WorkPackagesListInvalidQueryService, useValue: { restoreQuery } },
        { provide: WorkPackagesQueryViewService, useValue: {} },
        WorkPackagesListService,
      ],
    }).compileComponents();

    service = TestBed.inject(WorkPackagesListService);
    querySpace = TestBed.inject(IsolatedQuerySpace);
  });

  describe('conditionallyLoadForm', () => {
    it('issues a single request when called concurrently for the same query', async () => {
      const form = formFor('/api/v3/queries/form');
      givenLoadedForm(form, of([form, {}]).pipe(delay(1)));

      const results = await Promise.all([
        service.conditionallyLoadForm(queryFor('/api/v3/queries/form')),
        service.conditionallyLoadForm(queryFor('/api/v3/queries/form')),
      ]);

      expect(load).toHaveBeenCalledTimes(1);
      expect(results).toEqual([form, form]);
    });

    it('reuses the loaded form once it is in the query space', async () => {
      const form = formFor('/api/v3/queries/form');
      givenLoadedForm(form);

      await service.conditionallyLoadForm(queryFor('/api/v3/queries/form'));
      const reused = await service.conditionallyLoadForm(queryFor('/api/v3/queries/form'));

      expect(load).toHaveBeenCalledTimes(1);
      expect(reused).toBe(form);
    });

    it('loads again when the query points to a different form', async () => {
      const first = formFor('/api/v3/queries/form');
      const second = formFor('/api/v3/queries/42/form');
      givenLoadedForm(first);
      givenLoadedForm(second);

      await service.conditionallyLoadForm(queryFor('/api/v3/queries/form'));
      const reloaded = await service.conditionallyLoadForm(queryFor('/api/v3/queries/42/form'));

      expect(load).toHaveBeenCalledTimes(2);
      expect(reloaded).toBe(second);
    });

    it('retries after a failed request instead of caching the rejection', async () => {
      const form = formFor('/api/v3/queries/form');
      load.mockReturnValueOnce(throwError(() => new Error('boom')));
      givenLoadedForm(form);

      await expect(service.conditionallyLoadForm(queryFor('/api/v3/queries/form'))).rejects.toThrow('boom');
      const retried = await service.conditionallyLoadForm(queryFor('/api/v3/queries/form'));

      expect(load).toHaveBeenCalledTimes(2);
      expect(retried).toBe(form);
    });
  });

  describe('recovering from a query that fails to load', () => {
    const loadedQuery = (href:string) => ({ $links: { update: { href } }, results: {} }) as unknown as QueryResource;
    const settled = () => new Promise((resolve) => { setTimeout(resolve); });

    let listRequests:Subject<QueryResource>[];
    let defaultQuery:Subject<QueryResource>;
    let recoveryForm:Subject<[QueryFormResource, QueryResource]>;

    const nextListRequest = () => {
      const request = new Subject<QueryResource>();
      listRequests.push(request);
      return request;
    };

    beforeEach(() => {
      listRequests = [];
      defaultQuery = new Subject();
      recoveryForm = new Subject();
      find.mockReturnValue(defaultQuery);
      listLoad.mockImplementation(() => nextListRequest());
      loadWithParams.mockReturnValue(recoveryForm);
      load.mockReturnValue(of([formFor('/api/v3/queries/form'), {}]));
    });

    it('restores the default query with the form of the faulty query', async () => {
      const form = formFor('/api/v3/queries/1/form');
      const restored = loadedQuery('/api/v3/queries/1/form');
      const loaded = firstValueFrom(service.fromQueryParams({ query_id: '1' }));

      listRequests[0].error(new Error('Invalid query'));
      recoveryForm.next([form, restored]);
      recoveryForm.complete();
      defaultQuery.next(restored);
      defaultQuery.complete();

      expect(await loaded).toBe(restored);
      expect(listRequests).toHaveLength(1);
      expect(restoreQuery).toHaveBeenCalledWith(restored, form);
      expect(restored.results).toMatchObject({ total: 0, pageSize: 20 });
      expect(restored.id).toBe('1');
      expect(initialize).toHaveBeenCalledWith(restored, restored.results);
      expect(updateStatesFromForm).toHaveBeenCalledWith(restored, form);
      expect(addError).toHaveBeenCalledExactlyOnceWith('js.work_packages.faulty_query.description', 'Invalid query');
    });

    it('fails the load when the form of the faulty query cannot be loaded either', async () => {
      const loaded = firstValueFrom(service.fromQueryParams({ query_id: '1' }));

      listRequests[0].error(new Error('Invalid query'));
      recoveryForm.error(new Error('No form'));

      await expect(loaded).rejects.toThrow('No form');
      expect(find).not.toHaveBeenCalled();
      expect(initialize).not.toHaveBeenCalled();
    });

    it('does not apply a recovery that a newer request has overtaken', async () => {
      const newer = loadedQuery('/api/v3/queries/2/form');
      service.fromQueryParams({ query_id: '1' }).subscribe({ error: () => undefined });
      listRequests[0].error(new Error('Invalid query'));

      const loaded = firstValueFrom(service.fromQueryParams({ query_id: '2' }));
      listRequests[1].next(newer);
      listRequests[1].complete();
      await loaded;

      recoveryForm.next([formFor('/api/v3/queries/1/form'), loadedQuery('/api/v3/queries/1/form')]);
      recoveryForm.complete();
      await settled();
      defaultQuery.next(loadedQuery('/api/v3/queries/1/form'));
      defaultQuery.complete();
      await settled();

      expect(initialize).toHaveBeenCalledTimes(1);
      expect(initialize).toHaveBeenCalledWith(newer, newer.results);
      expect(restoreQuery).not.toHaveBeenCalled();
    });
  });

  describe('loading a list', () => {
    const loadedQuery = { $links: { update: { href: '/api/v3/queries/form' } }, results: {} } as unknown as QueryResource;
    const requested = (call = 0) => listLoad.mock.calls[call][0] as WorkPackageListRequest;

    beforeEach(() => {
      load.mockReturnValue(of([formFor('/api/v3/queries/form'), {}]));
    });

    it('loads a request made before anyone subscribes', async () => {
      listLoad.mockReturnValue(of(loadedQuery));

      const requestedList = service.fromQueryParams({ query_id: '5' }, 'demo');

      expect(listLoad).not.toHaveBeenCalled();
      expect(await firstValueFrom(requestedList)).toBe(loadedQuery);
      expect(requested().href).toBe('/api/v3/queries/5');
      expect(requested().params).toMatchObject({ pageSize: 20 });
      expect(initialize).toHaveBeenCalledExactlyOnceWith(loadedQuery, loadedQuery.results);
    });

    it('unsubscribes from a load that a newer request replaces', () => {
      const cancelled = vi.fn();
      listLoad
        .mockReturnValueOnce(new Observable<QueryResource>(() => cancelled))
        .mockReturnValueOnce(new Subject<QueryResource>());
      service.fromQueryParams({ query_id: '5' }).subscribe();

      expect(cancelled).not.toHaveBeenCalled();

      service.fromQueryParams({ query_id: '6' }).subscribe();

      expect(cancelled).toHaveBeenCalledOnce();
      expect(requested(1).href).toBe('/api/v3/queries/6');
    });

    it('reloads a saved query from its own address with the given params', async () => {
      listLoad.mockReturnValue(of(loadedQuery));

      await firstValueFrom(service.loadQueryFromExisting({ id: '5' } as QueryResource, { offset: 2 }, 'demo'));

      expect(requested().href).toBe('/api/v3/queries/5');
      expect(requested().params).toMatchObject({ pageSize: 20, offset: 2 });
    });

    it('reloads an unsaved query from the default query of its project', async () => {
      listLoad.mockReturnValue(of(loadedQuery));

      await firstValueFrom(service.loadQueryFromExisting({ id: null } as QueryResource, { offset: 2 }, 'demo'));

      expect(requested().href).toBe('/api/v3/projects/demo/queries/default');
    });
  });
});
