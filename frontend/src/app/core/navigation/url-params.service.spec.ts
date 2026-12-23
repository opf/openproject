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
import { NavigationService } from 'core-app/core/navigation/navigation.service';
import { UrlParamsService } from 'core-app/core/navigation/url-params.service';

describe('UrlParamsService', () => {
  let service:UrlParamsService;

  beforeEach(() => {
    TestBed.configureTestingModule({ providers: [{ provide: NavigationService, useValue: {} }] });
    service = TestBed.inject(UrlParamsService);
  });

  describe('basePathWithoutDetails', () => {
    it.each([
      ['/projects/demo/work_packages', '/projects/demo/work_packages'],
      ['/projects/demo/work_packages/', '/projects/demo/work_packages'],
      ['/projects/demo/work_packages/details/42/overview', '/projects/demo/work_packages'],
      ['/projects/demo/work_packages/create_new', '/projects/demo/work_packages'],
      ['/projects/demo/work_packages/42/activity', '/projects/demo/work_packages'],
      ['/projects/demo/work_packages/42/', '/projects/demo/work_packages'],
      ['/projects/demo/calendars/7/', '/projects/demo/calendars/7'],
      ['/', '/'],
    ])('reduces %s to %s', (path, expected) => {
      expect(service.basePathWithoutDetails(path)).toBe(expected);
    });
  });

  describe('currentDetailsRouteParams', () => {
    it.each([
      ['/projects/demo/work_packages/details/42', { routingId: '42', tab: null }],
      ['/projects/demo/work_packages/details/42/', { routingId: '42', tab: null }],
      ['/projects/demo/work_packages/details/42/overview', { routingId: '42', tab: 'overview' }],
      ['/projects/demo/work_packages/details/42/overview/', { routingId: '42', tab: 'overview' }],
      ['/projects/demo/work_packages', null],
    ])('parses %s', (path, expected) => {
      expect(service.currentDetailsRouteParams(path)).toEqual(expected);
    });
  });

  describe('isCreatePaneOpen', () => {
    it.each([
      ['/projects/demo/work_packages/create_new', true],
      ['/projects/demo/work_packages/create_new/', true],
      ['/projects/demo/calendars/7/details/new', true],
      ['/projects/demo/calendars/7/details/new/', true],
      ['/projects/demo/work_packages', false],
      ['/projects/demo/work_packages/details/42', false],
    ])('detects the create pane for %s', (path, expected) => {
      expect(service.isCreatePaneOpen(path)).toBe(expected);
    });
  });

  describe('splitCreatePath', () => {
    it.each([
      ['/projects/demo/work_packages', '/projects/demo/work_packages/create_new'],
      ['/projects/demo/work_packages/', '/projects/demo/work_packages/create_new'],
      ['/work_packages/', '/work_packages/create_new'],
      ['/projects/demo/gantt/', '/projects/demo/gantt/create_new'],
      ['/projects/demo/calendars/7/', '/projects/demo/calendars/7/details/new'],
    ])('builds the create path for %s', (path, expected) => {
      expect(service.splitCreatePath(path)).toBe(expected);
    });
  });
});
