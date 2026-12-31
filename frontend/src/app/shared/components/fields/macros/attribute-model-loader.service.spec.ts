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
import { firstValueFrom, of, Subject, throwError } from 'rxjs';
import { type Mock, vi } from 'vitest';
import { ApiV3Service } from 'core-app/core/apiv3/api-v3.service';
import { CurrentProjectService } from 'core-app/core/current-project/current-project.service';
import { I18nService } from 'core-app/core/i18n/i18n.service';
import { HalResource } from 'core-app/features/hal/resources/hal-resource';
import { AttributeModelLoaderService } from 'core-app/shared/components/fields/macros/attribute-model-loader.service';

describe('AttributeModelLoaderService', () => {
  let service:AttributeModelLoaderService;
  let idSpy:Mock;
  let projectIdSpy:Mock;
  let filterSpy:Mock;
  let withOptionalProjectSpy:Mock;

  const wpResource = { id: '42' } as unknown as HalResource;

  beforeEach(async () => {
    idSpy = vi.fn().mockReturnValue({ get: () => of(wpResource) });
    projectIdSpy = vi.fn();

    filterSpy = vi.fn().mockReturnValue({ get: () => of({ elements: [wpResource] }) });
    withOptionalProjectSpy = vi
      .fn()
      .mockReturnValue({ work_packages: { filterByTypeaheadOrId: filterSpy } });

    const apiV3Stub = {
      work_packages: { id: idSpy },
      projects: { id: projectIdSpy },
      withOptionalProject: withOptionalProjectSpy,
    };

    await TestBed.configureTestingModule({
      providers: [
        AttributeModelLoaderService,
        { provide: ApiV3Service, useValue: apiV3Stub },
        { provide: CurrentProjectService, useValue: { id: 'demo-project' } },
        { provide: I18nService, useValue: { t: (key:string) => key } },
      ],
    }).compileComponents();

    service = TestBed.inject(AttributeModelLoaderService);
  });

  it('resolves a numeric id directly via the show endpoint', async () => {
    await firstValueFrom(service.require('workPackage', '42'));

    expect(idSpy).toHaveBeenCalledWith('42');
    expect(filterSpy).not.toHaveBeenCalled();
  });

  it('resolves a semantic identifier directly via the show endpoint', async () => {
    await firstValueFrom(service.require('workPackage', 'OP-19273'));

    expect(idSpy).toHaveBeenCalledWith('OP-19273');
    expect(withOptionalProjectSpy).not.toHaveBeenCalled();
  });

  it('routes a zero or zero-padded id through the show endpoint rather than a subject search', async () => {
    await firstValueFrom(service.require('workPackage', '0'));

    expect(idSpy).toHaveBeenCalledWith('0');
    expect(filterSpy).not.toHaveBeenCalled();

    idSpy.mockClear();

    await firstValueFrom(service.require('workPackage', '007'));

    expect(idSpy).toHaveBeenCalledWith('007');
    expect(filterSpy).not.toHaveBeenCalled();
  });

  it('resolves a free-text subject reference via the typeahead filter', async () => {
    await firstValueFrom(service.require('workPackage', 'Project start'));

    expect(filterSpy).toHaveBeenCalledWith('Project start', false, { pageSize: '1' });
    expect(idSpy).not.toHaveBeenCalled();
  });

  describe('when several macros reference the same resource', () => {
    it('loads the resource only once', async () => {
      const first = await firstValueFrom(service.require('workPackage', '42'));
      const second = await firstValueFrom(service.require('workPackage', '42'));

      expect([first, second]).toEqual([wpResource, wpResource]);
      expect(idSpy).toHaveBeenCalledTimes(1);
    });

    it('passes a failed request on to all of them', async () => {
      const response = new Subject<HalResource>();
      projectIdSpy.mockReturnValue({ get: () => response });

      const results = Promise.allSettled([
        firstValueFrom(service.require('project', 'nowhere')),
        firstValueFrom(service.require('project', 'nowhere')),
      ]);
      response.error('404');

      expect(await results).toEqual([
        { status: 'rejected', reason: '404' },
        { status: 'rejected', reason: '404' },
      ]);
      expect(projectIdSpy).toHaveBeenCalledTimes(1);
    });

    it('fails for all of them when no work package has the subject', async () => {
      const response = new Subject<{ elements:HalResource[] }>();
      filterSpy.mockReturnValue({ get: () => response });

      const results = Promise.allSettled([
        firstValueFrom(service.require('workPackage', 'Project start')),
        firstValueFrom(service.require('workPackage', 'Project start')),
      ]);
      response.next({ elements: [] });

      const notFound = { status: 'rejected', reason: 'js.editor.macro.attribute_reference.not_found' };
      expect(await results).toEqual([notFound, notFound]);
    });

    it('still resolves all of them when the page changes during the request', async () => {
      const response = new Subject<HalResource>();
      idSpy.mockReturnValue({ get: () => response });

      const results = Promise.all([
        firstValueFrom(service.require('workPackage', '42')),
        firstValueFrom(service.require('workPackage', '42')),
      ]);
      document.dispatchEvent(new Event('turbo:load'));
      response.next(wpResource);

      expect(await results).toEqual([wpResource, wpResource]);
    });
  });

  it('requests the resource again after a failed request', async () => {
    idSpy.mockReturnValueOnce({ get: () => throwError(() => '404') });

    await expect(firstValueFrom(service.require('workPackage', '42'))).rejects.toEqual('404');

    expect(await firstValueFrom(service.require('workPackage', '42'))).toEqual(wpResource);
  });

  it('requests the resource again on a new page', async () => {
    await firstValueFrom(service.require('workPackage', '42'));
    document.dispatchEvent(new Event('turbo:load'));
    await firstValueFrom(service.require('workPackage', '42'));

    expect(idSpy).toHaveBeenCalledTimes(2);
  });
});
