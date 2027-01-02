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
import { HttpTestingController, provideHttpClientTesting } from '@angular/common/http/testing';
import { provideHttpClient, withInterceptorsFromDi, withXhr } from '@angular/common/http';
import { AiSubjectSuggestionService, SubjectSuggestionError } from 'core-app/core/ai-actions/ai-subject-suggestion.service';
import { ConfigurationService } from 'core-app/core/config/configuration.service';

const path = '/ai/subject_suggestion';

const existingWorkPackage = {
  id: '123',
  _type: 'WorkPackage',
  type: { href: '/api/v3/types/45' },
  description: { format: 'markdown', raw: 'Edited in the form.' },
  customField12: { format: 'markdown', raw: 'Unsaved criteria.' },
};

const newWorkPackage = {
  id: 'new',
  _type: 'WorkPackage',
  project: { href: '/api/v3/projects/9' },
  type: { href: '/api/v3/types/46' },
  description: { format: 'markdown', raw: 'Login fails in Safari.' },
  customField12: { format: 'markdown', raw: 'User can log in.' },
  customField13: { format: 'markdown', raw: '' },
  customField14: 'Plain string',
};

describe('AiSubjectSuggestionService', () => {
  let service:AiSubjectSuggestionService;
  let http:HttpTestingController;
  let activeFeatureFlags:string[];

  beforeEach(() => {
    activeFeatureFlags = ['aiTextActions'];
    TestBed.configureTestingModule({
      providers: [
        AiSubjectSuggestionService,
        { provide: ConfigurationService, useValue: { get activeFeatureFlags() { return activeFeatureFlags; } } },
        provideHttpClient(withXhr(), withInterceptorsFromDi()),
        provideHttpClientTesting(),
      ],
    });
    service = TestBed.inject(AiSubjectSuggestionService);
    http = TestBed.inject(HttpTestingController);
  });

  afterEach(() => http.verify());

  describe('available', () => {
    it('asks the server once per work package and type', async () => {
      const first = service.available(existingWorkPackage);
      http.expectOne(`${path}?work_package_id=123&type_id=45`).flush(null, { status: 204, statusText: 'No Content' });

      expect(await first).toBe(true);
      expect(await service.available(existingWorkPackage)).toBe(true);
    });

    it('asks again after a failed check', async () => {
      const failed = service.available(existingWorkPackage);
      http.expectOne(`${path}?work_package_id=123&type_id=45`).flush(null, { status: 502, statusText: 'Bad Gateway' });
      expect(await failed).toBe(false);

      const offline = service.available(existingWorkPackage);
      http.expectOne(`${path}?work_package_id=123&type_id=45`).error(new ProgressEvent('error'));
      expect(await offline).toBe(false);

      const recovered = service.available(existingWorkPackage);
      http.expectOne(`${path}?work_package_id=123&type_id=45`).flush(null, { status: 204, statusText: 'No Content' });
      expect(await recovered).toBe(true);
    });

    it('is not available without the feature flag, for other resources or without a project', async () => {
      expect(await service.available({ id: '1', _type: 'Project' })).toBe(false);
      expect(await service.available({ id: 'new', _type: 'WorkPackage' })).toBe(false);
      activeFeatureFlags = [];
      expect(await service.available(existingWorkPackage)).toBe(false);
      http.expectNone(() => true);
    });
  });

  describe('suggest', () => {
    it('sends the unsaved form values of a saved work package and returns the subject', async () => {
      const subject = service.suggest(existingWorkPackage, ['customField12']);
      const request = http.expectOne({ method: 'POST', url: path });
      expect(request.request.body).toEqual({
        work_package_id: '123',
        type_id: '45',
        description: 'Edited in the form.',
        custom_fields: { 12: 'Unsaved criteria.' },
      });
      request.flush({ subject: 'Fix login in Safari' });

      expect(await subject).toBe('Fix login in Safari');
    });

    it('sends the form values of a new work package', async () => {
      const subject = service.suggest(newWorkPackage, ['customField12', 'customField13']);
      const request = http.expectOne({ method: 'POST', url: path });
      expect(request.request.body).toEqual({
        project_id: '9',
        type_id: '46',
        description: 'Login fails in Safari.',
        custom_fields: { 12: 'User can log in.' },
      });
      request.flush({ subject: 'Fix login in Safari' });

      expect(await subject).toBe('Fix login in Safari');
    });

    it('fails with the message of the server', async () => {
      const subject = service.suggest(existingWorkPackage, []);
      http.expectOne({ method: 'POST', url: path })
        .flush({ error: 'The AI service is busy.' }, { status: 422, statusText: 'Unprocessable Content' });

      await expect(subject).rejects.toThrow(new SubjectSuggestionError('The AI service is busy.'));
    });
  });
});
