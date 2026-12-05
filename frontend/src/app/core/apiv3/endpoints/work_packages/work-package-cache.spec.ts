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

import { Injector } from '@angular/core';
import { TestBed } from '@angular/core/testing';
import { I18nService } from 'core-app/core/i18n/i18n.service';
import { ToastService } from 'core-app/shared/components/toaster/toast.service';
import { PathHelperService } from 'core-app/core/path-helper/path-helper.service';
import { WorkPackageResource } from 'core-app/features/hal/resources/work-package-resource';
import { HalResourceService } from 'core-app/features/hal/services/hal-resource.service';
import { SchemaCacheService } from 'core-app/core/schemas/schema-cache.service';
import { States } from 'core-app/core/states/states.service';
import { firstValueFrom } from 'rxjs';
import { take, toArray } from 'rxjs/operators';
import { WorkPackagesActivityService } from 'core-app/features/work-packages/components/wp-single-view-tabs/activity-panel/wp-activity.service';
import { ConfigurationService } from 'core-app/core/config/configuration.service';
import { WorkPackageNotificationService } from 'core-app/features/work-packages/services/notifications/work-package-notification.service';
import { WorkPackageCache } from 'core-app/core/apiv3/endpoints/work_packages/work-package.cache';
import { TimezoneService } from 'core-app/core/datetime/timezone.service';
import { HalResourceNotificationService } from 'core-app/features/hal/services/hal-resource-notification.service';
import { OpenprojectHalModule } from 'core-app/features/hal/openproject-hal.module';
import { provideHttpClientTesting } from '@angular/common/http/testing';
import { provideHttpClient, withInterceptorsFromDi, withXhr } from '@angular/common/http';

describe('WorkPackageCache', () => {
  let injector:Injector;
  let states:States;
  let workPackageCache:WorkPackageCache;
  let schemaCacheService:SchemaCacheService;
  let dummyWorkPackages:WorkPackageResource[] = [];

  beforeEach(() => {
    TestBed.configureTestingModule({
      imports: [OpenprojectHalModule],
      providers: [
        States,
        HalResourceService,
        TimezoneService,
        WorkPackagesActivityService,
        SchemaCacheService,
        PathHelperService,
        { provide: ConfigurationService, useValue: {} },
        { provide: I18nService, useValue: { t: (..._args:any[]) => 'translation' } },
        { provide: WorkPackageResource, useValue: {} },
        { provide: ToastService, useValue: {} },
        { provide: HalResourceNotificationService, useValue: { handleRawError: () => false } },
        { provide: WorkPackageNotificationService, useValue: {} },
        provideHttpClient(withXhr(), withInterceptorsFromDi()),
        provideHttpClientTesting(),
      ]
    });

    injector = TestBed.inject(Injector);
    states = TestBed.inject(States);
    schemaCacheService = TestBed.inject(SchemaCacheService);
    workPackageCache = new WorkPackageCache(injector, states.workPackages);

    // sinon.stub(schemaCacheService, 'ensureLoaded').returns(Promise.resolve(true));
    vi.spyOn(schemaCacheService, 'ensureLoaded').mockResolvedValue(true as any);

    const workPackage1 = new WorkPackageResource(injector, {
      id: '1',
      _links: {
        self: '',
      },
    }, true, (_wp:WorkPackageResource) => undefined, 'WorkPackage');

    dummyWorkPackages = [workPackage1 as any];
  });

  it('returns a work package after the list has been initialized', async () => {
    const emittedWorkPackage = firstValueFrom(
      workPackageCache.state('1').values$().pipe(take(1)),
    );

    workPackageCache.updateWorkPackageList(dummyWorkPackages);

    await expect(emittedWorkPackage).resolves.toMatchObject({ id: '1' });
  });

  it('should return/stream a work package every time it gets updated', async () => {
    const emittedWorkPackages = firstValueFrom(
      workPackageCache.state('1').values$().pipe(take(3), toArray()),
    );

    workPackageCache.updateWorkPackageList([dummyWorkPackages[0]], false);
    workPackageCache.updateWorkPackageList([dummyWorkPackages[0]], false);
    workPackageCache.updateWorkPackageList([dummyWorkPackages[0]], false);

    const values = await emittedWorkPackages;

    expect(values).toHaveLength(3);
    expect(values.map((wp) => wp.id)).toEqual(['1', '1', '1']);
  });

  describe('with work packages lacking excluded properties', () => {
    let reload:ReturnType<typeof vi.fn<(id:string) => void>>;

    const buildWorkPackage = (source:object) => TestBed.inject(HalResourceService).createHalResourceOfClass(WorkPackageResource, {
      _type: 'WorkPackage',
      id: '1',
      _links: { self: { href: '/api/v3/work_packages/1' } },
      ...source,
    }) as unknown as WorkPackageResource;

    const complete = () => buildWorkPackage({ lockVersion: 3, subject: 'Old', description: { raw: 'Text' } });
    const partial = (lockVersion:number) => buildWorkPackage({
      lockVersion,
      subject: 'New',
      _meta: { excluded: ['description'] },
    });

    const cached = () => workPackageCache.state('1').value!;

    beforeEach(() => {
      reload = vi.fn<(id:string) => void>();
      workPackageCache = new WorkPackageCache(injector, states.workPackages, reload);
    });

    it('keeps a partial work package as is when nothing complete is cached', async () => {
      await workPackageCache.updateWorkPackage(partial(3), true);

      expect(cached().subject).toBe('New');
      expect(cached().$source).not.toHaveProperty('description');
      expect(reload).not.toHaveBeenCalled();
    });

    it('carries the excluded properties over from the cached work package', async () => {
      await workPackageCache.updateWorkPackage(complete(), true);
      await workPackageCache.updateWorkPackage(partial(3), true);

      expect(cached().subject).toBe('New');
      expect(cached().description).toEqual({ raw: 'Text' });
      expect(reload).not.toHaveBeenCalled();
    });

    it('reloads the work package when the carried over properties are outdated', async () => {
      await workPackageCache.updateWorkPackage(complete(), true);
      await workPackageCache.updateWorkPackage(partial(4), true);

      expect(cached().description).toEqual({ raw: 'Text' });
      expect(reload).toHaveBeenCalledWith('1');
    });

    it('carries the excluded properties over when updating from a list', async () => {
      await workPackageCache.updateWorkPackage(complete(), true);
      const updated = firstValueFrom(
        workPackageCache.state('1').values$().pipe(take(2), toArray()),
      );

      workPackageCache.updateWorkPackageList([partial(4)]);

      const [, value] = await updated;
      expect(value.subject).toBe('New');
      expect(value.description).toEqual({ raw: 'Text' });
      expect(reload).toHaveBeenCalledWith('1');
    });
  });
});
