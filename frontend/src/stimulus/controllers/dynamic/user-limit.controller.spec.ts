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

import { setupStimulusTest, type StimulusTestContext } from 'core-stimulus/test-helpers';
import UserLimitController from './user-limit.controller';

describe('user limit controller', () => {
  let ctx:StimulusTestContext;

  const formContent = `
    <opce-members-autocompleter>
      <input type="text" aria-label="Users">
    </opce-members-autocompleter>
    <div role="alert" class="d-none" data-user-limit-target="limitWarning">User limit reached</div>
  `;

  const selectUsers = (...ids:(string|number)[]) => {
    ctx.container.querySelector('opce-members-autocompleter')!
      .dispatchEvent(new CustomEvent('change', { detail: ids.map((id) => ({ id })) }));
  };

  const warning = () => ctx.screen.getByText('User limit reached');

  beforeEach(async () => {
    ctx = await setupStimulusTest({
      controllers: { 'user-limit': UserLimitController },
    });

    await ctx.mount(`
      <div id="form-wrapper"
           data-controller="user-limit"
           data-user-limit-open-seats-value="0"
           data-user-limit-member-autocompleter-value="true">
        ${formContent}
      </div>
    `);
  });

  afterEach(() => {
    ctx.dispose();
  });

  it('shows the warning when inviting more users by email than there are open seats', () => {
    selectUsers('new@example.com');

    expect(warning()).not.toHaveClass('d-none');
  });

  it('hides the warning again when only existing users are selected', () => {
    selectUsers('new@example.com');
    selectUsers(42);

    expect(warning()).toHaveClass('d-none');
  });

  it('keeps working after a turbo stream replaced the autocompleter', async () => {
    ctx.container.querySelector('#form-wrapper')!.innerHTML = formContent;
    await ctx.nextFrame();

    selectUsers('new@example.com');

    expect(warning()).not.toHaveClass('d-none');
  });

  it('ignores change events from inputs inside the autocompleter', () => {
    selectUsers('new@example.com');
    ctx.screen.getByRole('textbox', { name: 'Users' }).dispatchEvent(new Event('change', { bubbles: true }));

    expect(warning()).not.toHaveClass('d-none');
  });
});
