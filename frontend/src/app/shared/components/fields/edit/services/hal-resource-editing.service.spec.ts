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

import { type Mock } from 'vitest';
import { TestBed } from '@angular/core/testing';
import { HttpErrorResponse } from '@angular/common/http';
import { ConfigurationService } from 'core-app/core/config/configuration.service';
import { HalEventsService } from 'core-app/features/hal/services/hal-events.service';
import { HookService } from 'core-app/features/plugins/hook-service';
import { HalError } from 'core-app/features/hal/services/hal-error';
import { ErrorResource } from 'core-app/features/hal/resources/error-resource';
import { HalResource } from 'core-app/features/hal/resources/hal-resource';
import { SchemaCacheService } from 'core-app/core/schemas/schema-cache.service';
import { ResourceChangeset } from 'core-app/shared/components/fields/changeset/resource-changeset';
import { HalResourceEditingService } from './hal-resource-editing.service';

describe('HalResourceEditingService concurrent edit merge', () => {
  let service:HalResourceEditingService;
  let activeFeatureFlags:string[];

  const conflict = (identifier = 'urn:openproject-org:api:v3:errors:UpdateConflict') => new HalError(
    new HttpErrorResponse({ status: 409 }),
    { errorIdentifier: identifier } as unknown as ErrorResource,
  );

  const workPackage = (source:Record<string, unknown>, fetch?:() => Promise<HalResource>) => ({
    id: '1',
    $source: source,
    $links: { self: fetch },
    state: null,
    retainFrom: vi.fn(),
    push: vi.fn(),
  }) as unknown as HalResource;

  let updatePristineResource:Mock;
  let getForm:Mock;

  const changeFor = (original:HalResource, changedAttributes:string[]) => {
    updatePristineResource = vi.fn();
    getForm = vi.fn().mockResolvedValue({});
    return {
      pristineResource: original,
      changedAttributes,
      updatePristineResource,
      getForm,
    } as unknown as ResourceChangeset;
  };

  beforeEach(() => {
    activeFeatureFlags = ['workPackageConcurrentEditMerge'];
    TestBed.configureTestingModule({
      providers: [
        HalResourceEditingService,
        { provide: ConfigurationService, useValue: { get activeFeatureFlags() { return activeFeatureFlags; } } },
        { provide: HalEventsService, useValue: { push: vi.fn() } },
        { provide: HookService, useValue: {} },
      ],
    });
    service = TestBed.inject(HalResourceEditingService);
  });

  it('moves the change onto the current version when someone else changed other attributes', async () => {
    const current = workPackage({ subject: 'Renamed', estimatedTime: 'PT1H', lockVersion: 2 });
    const original = workPackage({ subject: 'Original', estimatedTime: 'PT1H', lockVersion: 1 }, () => Promise.resolve(current));
    const change = changeFor(original, ['estimatedTime']);

    await expect(service.rebaseAfterConflict(change, conflict())).resolves.toBe(true);

    expect(updatePristineResource).toHaveBeenCalledWith(current);
    expect(getForm).toHaveBeenCalledWith(true);
  });

  it('keeps the conflict when someone else changed the same attribute', async () => {
    const current = workPackage({ subject: 'Theirs' });
    const original = workPackage({ subject: 'Original' }, () => Promise.resolve(current));
    const change = changeFor(original, ['subject']);

    await expect(service.rebaseAfterConflict(change, conflict())).resolves.toBe(false);
    expect(updatePristineResource).not.toHaveBeenCalled();
  });

  it('keeps the conflict when someone else changed a linked attribute', async () => {
    const current = workPackage({ startDate: '2026-12-01', dueDate: '2026-12-10' });
    const original = workPackage({ startDate: '2026-12-02', dueDate: '2026-12-10' }, () => Promise.resolve(current));

    await expect(service.rebaseAfterConflict(changeFor(original, ['dueDate']), conflict())).resolves.toBe(false);
  });

  it('keeps the conflict when someone else changed the type', async () => {
    const current = workPackage({ _links: { type: { href: '/api/v3/types/2' } } });
    const original = workPackage({ _links: { type: { href: '/api/v3/types/1' } } }, () => Promise.resolve(current));

    await expect(service.rebaseAfterConflict(changeFor(original, ['subject']), conflict())).resolves.toBe(false);
  });

  it('leaves other errors alone', async () => {
    const fetch = vi.fn();
    const original = workPackage({}, fetch);

    await expect(service.rebaseAfterConflict(changeFor(original, ['subject']), conflict('urn:openproject-org:api:v3:errors:PropertyConstraintViolation'))).resolves.toBe(false);
    await expect(service.rebaseAfterConflict(changeFor(original, ['subject']), new Error('network'))).resolves.toBe(false);
    expect(fetch).not.toHaveBeenCalled();
  });

  it('does nothing without the feature flag', async () => {
    activeFeatureFlags = [];
    const fetch = vi.fn();
    const original = workPackage({}, fetch);

    await expect(service.rebaseAfterConflict(changeFor(original, ['subject']), conflict())).resolves.toBe(false);
    expect(fetch).not.toHaveBeenCalled();
  });

  it('keeps the conflict when the current version cannot be loaded', async () => {
    const original = workPackage({}, () => Promise.reject(new Error('gone')));

    await expect(service.rebaseAfterConflict(changeFor(original, ['subject']), conflict())).resolves.toBe(false);
  });

  describe('save', () => {
    it('sends the change again after a merge', async () => {
      const saved = workPackage({ subject: 'Renamed', estimatedTime: 'PT2H' });
      const update = vi.fn()
        .mockRejectedValueOnce(conflict())
        .mockResolvedValueOnce(saved);
      const current = workPackage({ subject: 'Renamed', estimatedTime: 'PT1H' });
      const original = workPackage({ subject: 'Original', estimatedTime: 'PT1H' }, () => Promise.resolve(current));
      (original.$links as Record<string, unknown>).updateImmediately = update;
      const change = changeFor(original, ['estimatedTime']);
      (change as unknown as Record<string, unknown>).buildRequestPayload = vi.fn().mockResolvedValue({});
      // the retry goes to the rebased resource
      updatePristineResource.mockImplementation((resource:HalResource) => {
        (resource.$links as Record<string, unknown>).updateImmediately = update;
        (change as unknown as { pristineResource:HalResource }).pristineResource = resource;
      });
      vi.spyOn(service as unknown as { onSaved:() => Promise<void> }, 'onSaved').mockResolvedValue();
      vi.spyOn(service as unknown as { complete:() => unknown }, 'complete').mockReturnValue('committed');

      await expect(service.save(change)).resolves.toBe('committed');
      expect(update).toHaveBeenCalledTimes(2);
    });

    it('throws the conflict when the attributes overlap', async () => {
      const error = conflict();
      const current = workPackage({ subject: 'Theirs' });
      const original = workPackage({ subject: 'Original' }, () => Promise.resolve(current));
      (original.$links as Record<string, unknown>).updateImmediately = vi.fn().mockRejectedValue(error);
      const change = changeFor(original, ['subject']);
      (change as unknown as Record<string, unknown>).buildRequestPayload = vi.fn().mockResolvedValue({});

      await expect(service.save(change)).rejects.toBe(error);
    });

    describe('without loading the form first', () => {
      const dateSchema = { type: 'Date', writable: true };
      const cachedSchema = { isAttributeEditable: () => true, ofProperty: () => dateSchema };

      let update:Mock;
      let loadForm:Mock;

      const version = (lockVersion:number, attributes:Record<string, unknown>, fetch?:() => Promise<HalResource>) => {
        const source = { startDate: '2026-12-01', dueDate: '2026-12-10', lockVersion, _links: {}, ...attributes };
        return {
          ...source,
          id: '1',
          href: '/api/v3/work_packages/1',
          $source: source,
          $links: { self: fetch, update: loadForm, updateImmediately: update },
          injector: { get: (token:unknown) => (token === SchemaCacheService ? { of: () => cachedSchema } : undefined) },
          state: null,
          retainFrom: vi.fn(),
        } as unknown as HalResource;
      };

      beforeEach(() => {
        update = vi.fn();
        loadForm = vi.fn().mockResolvedValue({
          payload: { $source: { _links: {} } },
          schema: { startDate: dateSchema, dueDate: dateSchema },
        });
        vi.spyOn(service as unknown as { onSaved:() => Promise<void> }, 'onSaved').mockResolvedValue();
      });

      it('does not request the form when there is no conflict', async () => {
        const change = new ResourceChangeset(version(1, {}));
        change.setValue('dueDate', '2026-12-12');
        update.mockResolvedValueOnce(version(2, { dueDate: '2026-12-12' }));

        await service.save(change, { loadForm: false });

        expect(loadForm).not.toHaveBeenCalled();
        expect(update).toHaveBeenCalledExactlyOnceWith({ dueDate: '2026-12-12', lockVersion: 1, _links: {} });
      });

      it('sends the change again with the current lock version after a merge', async () => {
        const current = version(2, { subject: 'Renamed' });
        const change = new ResourceChangeset(version(1, { subject: 'Original' }, () => Promise.resolve(current)));
        change.setValue('dueDate', '2026-12-12');
        update
          .mockRejectedValueOnce(conflict())
          .mockResolvedValueOnce(version(3, { subject: 'Renamed', dueDate: '2026-12-12' }));

        await service.save(change, { loadForm: false });

        expect(update).toHaveBeenCalledTimes(2);
        expect(update).toHaveBeenNthCalledWith(1, { dueDate: '2026-12-12', lockVersion: 1, _links: {} });
        expect(update).toHaveBeenNthCalledWith(2, { dueDate: '2026-12-12', lockVersion: 2, _links: {} });
        expect(loadForm).toHaveBeenCalledExactlyOnceWith({ dueDate: '2026-12-12', lockVersion: 2, _links: {} });
      });

      it('throws the conflict when someone else moved the dates', async () => {
        const error = conflict();
        const current = version(2, { startDate: '2026-12-03' });
        const change = new ResourceChangeset(version(1, {}, () => Promise.resolve(current)));
        change.setValue('dueDate', '2026-12-12');
        update.mockRejectedValue(error);

        await expect(service.save(change, { loadForm: false })).rejects.toBe(error);
        expect(update).toHaveBeenCalledTimes(1);
        expect(loadForm).not.toHaveBeenCalled();
      });
    });
  });
});
