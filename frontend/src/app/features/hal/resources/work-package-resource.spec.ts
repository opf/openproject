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
import { HalResourceService } from 'core-app/features/hal/services/hal-resource.service';
import { States } from 'core-app/core/states/states.service';
import { HalResourceNotificationService } from 'core-app/features/hal/services/hal-resource-notification.service';
import { SchemaCacheService } from 'core-app/core/schemas/schema-cache.service';
import { PathHelperService } from 'core-app/core/path-helper/path-helper.service';
import { LoadingIndicatorService } from 'core-app/core/loading-indicator/loading-indicator.service';
import { ConfigurationService } from 'core-app/core/config/configuration.service';
import { I18nService } from 'core-app/core/i18n/i18n.service';
import { WorkPackageCreateService } from 'core-app/features/work-packages/components/wp-new/wp-create.service';
import { WorkPackageNotificationService } from 'core-app/features/work-packages/services/notifications/work-package-notification.service';
import { WorkPackagesActivityService } from 'core-app/features/work-packages/components/wp-single-view-tabs/activity-panel/wp-activity.service';
import { ApiV3Service } from 'core-app/core/apiv3/api-v3.service';
import { TimezoneService } from 'core-app/core/datetime/timezone.service';
import { AttachmentCollectionResource } from 'core-app/features/hal/resources/attachment-collection-resource';
import { OpenprojectHalModule } from 'core-app/features/hal/openproject-hal.module';
import { UserResource } from 'core-app/features/hal/resources/user-resource';
import { initializeHalResourceConfig } from 'core-app/features/hal/services/hal-resource.config';
import { WorkPackageResource } from 'core-app/features/hal/resources/work-package-resource';
import { CallableHalLink } from 'core-app/features/hal/hal-link/hal-link';
import isNewResource from 'core-app/features/hal/helpers/is-new-resource';
import { WeekdayService } from 'core-app/core/days/weekday.service';
import { of } from 'rxjs';
import { provideHttpClientTesting } from '@angular/common/http/testing';
import { provideHttpClient, withInterceptorsFromDi, withXhr } from '@angular/common/http';

describe('WorkPackage', () => {
  let halResourceService:HalResourceService;

  let source:any;
  let workPackage:WorkPackageResource;

  const createWorkPackage = () => {
    source = source ?? { id: 'new' };
    workPackage = halResourceService.createHalResourceOfType('WorkPackage', { ...source });
  };

  const WeekdayServiceStub = {
    loadWeekdays: () => of(true),
  };

  beforeEach(async () => {
    await TestBed.configureTestingModule({
      imports: [OpenprojectHalModule],
      providers: [
        HalResourceService,
        States,
        TimezoneService,
        WorkPackagesActivityService,
        { provide: WeekdayService, useValue: WeekdayServiceStub },
        ConfigurationService,
        LoadingIndicatorService,
        PathHelperService,
        I18nService,
        ApiV3Service,
        { provide: HalResourceNotificationService, useValue: { handleRawError: () => false } },
        { provide: WorkPackageNotificationService, useValue: {} as any },
        { provide: WorkPackageCreateService, useValue: {} },
        { provide: SchemaCacheService, useValue: {} },
        provideHttpClient(withXhr(), withInterceptorsFromDi()),
        provideHttpClientTesting(),
      ]
    }).compileComponents();
    halResourceService = TestBed.inject(HalResourceService);

    halResourceService.registerResource('WorkPackage', {
      cls: WorkPackageResource,
      attrTypes: {
        parent: 'WorkPackage',
        ancestors: 'WorkPackage',
        children: 'WorkPackage',
      },
    });
  });

  describe('when creating an empty work package', () => {
    beforeEach(createWorkPackage);

    it('should have an attachments property of type `AttachmentCollectionResource`', () => {
      expect(workPackage.attachments).toEqual(expect.any(AttachmentCollectionResource));
    });

    it('should return true for `isNewResource`', () => {
      expect(isNewResource(workPackage)).toBeTruthy();
    });
  });

  describe('single-view metadata', () => {
    afterEach(() => { source = undefined; });

    it('keeps the API timestamp as an ISO string', () => {
      source = { id: 42, updatedAt: '2026-10-29T09:30:00Z' };
      createWorkPackage();

      expect(workPackage.updatedAt).toBe('2026-10-29T09:30:00Z');
    });

    it('builds an embedded author as a user resource', () => {
      source = { id: 42, _embedded: { author: { _type: 'User', id: 7, name: 'Author' } } };
      createWorkPackage();

      expect(workPackage.author).toBeInstanceOf(UserResource);
      expect(workPackage.author.id).toBe('7');
    });

    it('builds a linked author as a user resource using the production mapping', () => {
      initializeHalResourceConfig(halResourceService)();
      source = { id: 42, _links: { author: { href: '/api/v3/users/7', title: 'Author' } } };
      createWorkPackage();

      expect(workPackage.author).toBeInstanceOf(UserResource);
      expect(workPackage.author.id).toBe('7');
      expect(workPackage.author.name).toBe('Author');
    });
  });

  describe('push', () => {
    let updateWorkPackage:ReturnType<typeof vi.fn>;
    let refresh:ReturnType<typeof vi.fn>;
    let id:ReturnType<typeof vi.fn>;

    beforeEach(() => {
      updateWorkPackage = vi.fn(() => Promise.resolve());
      refresh = vi.fn(() => Promise.resolve());
      id = vi.fn(() => ({ refresh }));
      const workPackages = TestBed.inject(ApiV3Service).work_packages;
      vi.spyOn(workPackages, 'cache', 'get').mockReturnValue({ updateWorkPackage } as never);
      vi.spyOn(workPackages, 'id').mockImplementation(id as never);
      vi.spyOn(TestBed.inject(WorkPackagesActivityService), 'clear').mockImplementation(() => undefined);
    });
    afterEach(() => { source = undefined; });

    it('caches an embedded parent instead of refetching it', async () => {
      source = {
        id: 42,
        _links: { self: { href: '/api/v3/work_packages/42' }, parent: { href: '/api/v3/work_packages/7' } },
        _embedded: {
          parent: { _type: 'WorkPackage', id: 7, _links: { self: { href: '/api/v3/work_packages/7' } } },
        },
      };
      createWorkPackage();

      await workPackage.push(workPackage);

      expect(updateWorkPackage).toHaveBeenCalledWith(expect.objectContaining({ id: '7' }));
      expect(refresh).not.toHaveBeenCalled();
    });

    it('refetches a parent that is only linked', async () => {
      source = {
        id: 42,
        _links: { self: { href: '/api/v3/work_packages/42' }, parent: { href: '/api/v3/work_packages/7' } },
      };
      createWorkPackage();

      await workPackage.push(workPackage);

      expect(refresh).toHaveBeenCalledOnce();
      expect(updateWorkPackage).toHaveBeenCalledExactlyOnceWith(workPackage);
    });
  });

  describe('displayId', () => {
    afterEach(() => {
      source = undefined;
    });

    describe('when displayId is present (semantic mode)', () => {
      beforeEach(() => {
        source = { id: 42, displayId: 'PROJ-7' };
        createWorkPackage();
      });

      it('should return the semantic identifier', () => {
        expect(workPackage.displayId).toEqual('PROJ-7');
      });

      it('should not override the numeric id', () => {
        expect(workPackage.id).toEqual('42');
      });
    });

    describe('when displayId is present (classic mode)', () => {
      beforeEach(() => {
        source = { id: 42, displayId: '42' };
        createWorkPackage();
      });

      it('should return the numeric displayId as string', () => {
        expect(workPackage.displayId).toEqual('42');
      });
    });

    describe('when displayId is absent but present on the self link (linked ancestor/child)', () => {
      beforeEach(() => {
        source = {
          _links: {
            self: {
              href: '/api/v3/work_packages/11099',
              title: 'subj child',
              displayId: 'ACSMT-15',
            },
          },
        };
        createWorkPackage();
      });

      it('should fall back to the semantic identifier on the self link', () => {
        expect(workPackage.displayId).toEqual('ACSMT-15');
      });
    });

    describe('when built from a parent work package _links.ancestors array', () => {
      // Mirrors the real HAL pipeline: the parent exposes an ancestors link
      // array; each entry carries displayId alongside href/title; the builder
      // creates an ancestor WorkPackageResource through HalLink, which must
      // preserve displayId end-to-end.
      beforeEach(() => {
        source = {
          _links: {
            self: { href: '/api/v3/work_packages/42' },
            ancestors: [
              {
                href: '/api/v3/work_packages/11099',
                title: 'subj child',
                displayId: 'ACSMT-15',
              },
            ],
          },
        };
        createWorkPackage();
      });

      it('surfaces the semantic displayId on each ancestor resource', () => {
        const ancestor = (workPackage as any).ancestors[0] as WorkPackageResource;

        expect(ancestor.displayId).toEqual('ACSMT-15');
      });
    });

  });

  describe('formattedId', () => {
    afterEach(() => {
      source = undefined;
    });

    it('should return semantic identifier without hash prefix', () => {
      source = { id: 42, displayId: 'PROJ-7' };
      createWorkPackage();

      expect(workPackage.formattedId).toEqual('PROJ-7');
    });

    it('should prefix numeric id with # in classic mode', () => {
      source = { id: 42, displayId: '42' };
      createWorkPackage();

      expect(workPackage.formattedId).toEqual('#42');
    });

  });

  describe('subjectWithId', () => {
    afterEach(() => {
      source = undefined;
    });

    it('should include semantic displayId without hash in parentheses', () => {
      source = { id: 42, displayId: 'PROJ-7', subject: 'Fix the bug' };
      createWorkPackage();

      expect(workPackage.subjectWithId()).toEqual('Fix the bug (PROJ-7)');
    });

    it('should include hash-prefixed numeric id in classic mode', () => {
      source = { id: 42, displayId: '42', subject: 'Fix the bug' };
      createWorkPackage();

      expect(workPackage.subjectWithId()).toEqual('Fix the bug (#42)');
    });

    it('should omit id suffix for new resources', () => {
      source = { subject: 'New task' };
      createWorkPackage();

      expect(workPackage.subjectWithId()).toEqual('New task');
    });

    describe('when the subject needs truncating', () => {
      const subject = 'Fix the very long bug in the board header';

      it('should fit the subject and numeric id within the given length', () => {
        source = { id: 42, displayId: '42', subject };
        createWorkPackage();

        const result = workPackage.subjectWithId(30);

        expect(result).toEqual('Fix the very long bug… (#42)');
        expect(result.length).toBeLessThanOrEqual(30);
      });

      it('should account for a longer semantic id', () => {
        source = { id: 42, displayId: 'PROJ-7', subject };
        createWorkPackage();

        const result = workPackage.subjectWithId(30);

        expect(result).toEqual('Fix the very long… (PROJ-7)');
        expect(result.length).toBeLessThanOrEqual(30);
      });

      it('should cut within a word when the subject has no whitespace', () => {
        source = { id: 42, displayId: '42', subject: 'Supercalifragilisticexpialidocious' };
        createWorkPackage();

        expect(workPackage.subjectWithId(20)).toEqual('Supercalifrag… (#42)');
      });

      it('should not truncate when the length is 0', () => {
        source = { id: 42, displayId: '42', subject };
        createWorkPackage();

        expect(workPackage.subjectWithId(0)).toEqual(`${subject} (#42)`);
      });
    });
  });

  describe('when retrieving `canAddAttachment`', () => {
    beforeEach(createWorkPackage);

    it('should be true for new work packages', () => {
      expect(workPackage.canAddAttachments).toEqual(true);
    });

    it('when work package is not new', () => {
      workPackage.$source.id = 420;

      expect(workPackage.canAddAttachments).toEqual(false);
    });

    it('when the work package has no `addAttachment` link and is not new', () => {
      workPackage.$source.id = 69;
      workPackage.$links.addAttachment = null as any;

      expect(workPackage.canAddAttachments).toEqual(false);
    });

    it('when the work package has an `addAttachment` link', () => {
      workPackage.$links.addAttachment = (() => Promise.resolve()) as unknown as CallableHalLink;

      expect(workPackage.canAddAttachments).toEqual(true);
    });
  });
});
