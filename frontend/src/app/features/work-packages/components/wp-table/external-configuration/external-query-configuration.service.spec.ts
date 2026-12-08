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

import { Component } from '@angular/core';
import { TestBed } from '@angular/core/testing';
import { ExternalQueryConfigurationService } from './external-query-configuration.service';

@Component({ selector: 'op-test-query-editor', template: 'Query editor' })
class QueryEditorStubComponent {}

describe('ExternalQueryConfigurationService', () => {
  let service:ExternalQueryConfigurationService;

  beforeEach(() => {
    service = TestBed.inject(ExternalQueryConfigurationService);
    vi.spyOn(service, 'externalQueryConfigurationComponent').mockResolvedValue(QueryEditorStubComponent);
  });

  afterEach(() => service.detach());

  it('opens the query editor', async () => {
    await service.show({ currentQuery: {}, callback: () => undefined }, new AbortController().signal);

    expect(document.querySelector('op-test-query-editor')).toBeInTheDocument();
  });

  it('does not open the query editor once its caller is gone', async () => {
    const lifetime = new AbortController();

    const shown = service.show({ currentQuery: {}, callback: () => undefined }, lifetime.signal);
    lifetime.abort();
    await shown;

    expect(document.querySelector('op-test-query-editor')).toBeNull();
  });
});
