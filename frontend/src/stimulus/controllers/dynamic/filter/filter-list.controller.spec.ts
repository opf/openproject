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

import { fireEvent, within } from '@testing-library/dom';
import { setupStimulusTest, type StimulusTestContext } from 'core-stimulus/test-helpers';
import FilterListController from './filter-list.controller';

describe('FilterListController no-results status', () => {
  let ctx:StimulusTestContext;

  beforeEach(async () => {
    ctx = await setupStimulusTest({ controllers: { 'filter--filter-list': FilterListController } });
    await ctx.mount(`
      <style>.d-none { display: none; }</style>
      <div data-controller="filter--filter-list">
        <input aria-label="Search" data-filter--filter-list-target="filter"
               data-action="input->filter--filter-list#filterLists">
        <div role="status" aria-live="polite">
          <div class="d-none" data-filter--filter-list-target="noResultsText">
            <div class="blankslate"><h3>No items found</h3></div>
          </div>
        </div>
        <ul>
          <li data-filter--filter-list-target="searchItem"><a href="#alpha">Alpha planner</a></li>
          <li data-filter--filter-list-target="searchItem"><a href="#beta">Beta planner</a></li>
        </ul>
      </div>
    `);
  });

  afterEach(() => ctx?.dispose());

  it('keeps the status mounted and focus in the search field across repeated empty searches', () => {
    const status = ctx.screen.getByRole('status');
    const message = within(status).getByRole('heading', { level: 3, name: 'No items found', hidden: true });
    const input = ctx.screen.getByRole('textbox', { name: 'Search' });
    input.focus();

    expect(status).toHaveAttribute('aria-live', 'polite');
    expect(status).toBeVisible();
    expect(message).not.toBeVisible();

    for (let cycle = 0; cycle < 2; cycle += 1) {
      fireEvent.input(input, { target: { value: `missing${cycle}` } });

      expect(ctx.screen.getByRole('status')).toBe(status);
      expect(message).toBeVisible();
      expect(ctx.screen.queryAllByRole('link')).toHaveLength(0);
      expect(input).toHaveFocus();

      fireEvent.input(input, { target: { value: 'alpha' } });

      expect(ctx.screen.getByRole('status')).toBe(status);
      expect(message).not.toBeVisible();
      expect(ctx.screen.getByRole('link', { name: 'Alpha planner' })).toBeVisible();
      expect(input).toHaveFocus();
    }

    fireEvent.input(input, { target: { value: '' } });

    expect(message).not.toBeVisible();
    expect(ctx.screen.getAllByRole('link')).toHaveLength(2);
    expect(status.querySelector('a')).toBeNull();
    expect(input).toHaveFocus();
  });
});
