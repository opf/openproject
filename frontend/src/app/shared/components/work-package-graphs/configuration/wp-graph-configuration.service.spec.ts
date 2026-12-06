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
import { Subject } from 'rxjs';
import { I18nService } from 'core-app/core/i18n/i18n.service';
import { ApiV3Service } from 'core-app/core/apiv3/api-v3.service';
import { CurrentProjectService } from 'core-app/core/current-project/current-project.service';
import { WorkPackageNotificationService } from 'core-app/features/work-packages/services/notifications/work-package-notification.service';
import { QueryResource } from 'core-app/features/hal/resources/query-resource';
import { WpGraphConfiguration } from './wp-graph-configuration';
import { WpGraphConfigurationService } from './wp-graph-configuration.service';

describe('WpGraphConfigurationService', () => {
  let responses:Subject<QueryResource>[];
  let service:WpGraphConfigurationService;

  const query = (label:string) => ({ results: { groups: [{ value: label }] } }) as unknown as QueryResource;

  beforeEach(() => {
    responses = [];

    TestBed.configureTestingModule({
      providers: [
        WpGraphConfigurationService,
        { provide: I18nService, useValue: { t: (key:string) => key } },
        { provide: WorkPackageNotificationService, useValue: {} },
        { provide: CurrentProjectService, useValue: { identifier: 'project' } },
        {
          provide: ApiV3Service,
          useValue: {
            queries: {
              find: () => {
                const response = new Subject<QueryResource>();
                responses.push(response);
                return response;
              },
            },
          },
        },
      ],
    });

    service = TestBed.inject(WpGraphConfigurationService);
  });

  it('keeps a response for a replaced configuration out of the current one', async () => {
    service.configuration = new WpGraphConfiguration([{ name: 'first' }], {}, 'bar');
    void service.reloadQueries();
    service.configuration = new WpGraphConfiguration([{ name: 'second' }], {}, 'bar');
    const reload = service.reloadQueries();

    responses[0].next(query('first'));
    responses[1].next(query('second'));
    await reload;

    expect(service.datasets.map(({ label }) => label)).toEqual(['second']);
  });
});
