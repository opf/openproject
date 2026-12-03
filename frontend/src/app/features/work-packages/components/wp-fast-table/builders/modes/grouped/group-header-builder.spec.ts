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

import { within } from '@testing-library/dom';
import { TimezoneService } from 'core-app/core/datetime/timezone.service';
import { buildTable, TableHarness } from '../../../testing/table-harness';

const morning = '2026-12-03T08:00:00.000Z';
const evening = '2026-12-03T18:30:00.000Z';

describe('Grouped table headers', () => {
  let harness:TableHarness;
  const formattedDatetime = vi.fn((value:string) => `formatted ${value}`);

  const render = async (fieldType:string) => {
    harness = buildTable({
      workPackages: [
        { id: '1', attributes: { customField1: morning } },
        { id: '2', attributes: { customField1: evening } },
        { id: '3', attributes: { customField1: evening } },
      ],
      groupBy: 'customField1',
      groups: [
        { value: morning, href: '', count: 1 },
        { value: evening, href: '', count: 2 },
      ],
      schemas: [{ customField1: { type: fieldType, name: 'Kickoff' } }],
      providers: [{ provide: TimezoneService, useValue: { formattedDatetime } }],
    });
    await harness.render();
  };

  afterEach(async () => {
    formattedDatetime.mockClear();
    await harness.destroy();
  });

  it('formats a datetime group value with the user settings', async () => {
    await render('DateTime');

    expect(within(harness.groupHeader(0)).getByText(`formatted ${morning}`, { exact: false })).toBeInTheDocument();
    expect(within(harness.groupHeader(1)).getByText(`formatted ${evening}`, { exact: false })).toBeInTheDocument();
    expect(formattedDatetime).toHaveBeenCalledWith(morning);
  });

  it('shows other group values as they are', async () => {
    await render('String');

    expect(within(harness.groupHeader(0)).getByText(morning, { exact: false })).toBeInTheDocument();
    expect(formattedDatetime).not.toHaveBeenCalled();
  });
});
