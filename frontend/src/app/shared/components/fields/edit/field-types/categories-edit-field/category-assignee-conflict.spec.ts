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

import { needsAssigneeResolution, needsInitialResolution } from './category-assignee-conflict';

describe('needsAssigneeResolution', () => {
  const anna = { href: '/api/v3/users/1' };
  const ben = { href: '/api/v3/users/2' };

  it('is false when no added category has a default assignee', () => {
    expect(needsAssigneeResolution([{}, { defaultAssignee: null }], null)).toBe(false);
  });

  it('is false when every default assignee is the current assignee', () => {
    expect(needsAssigneeResolution([{ defaultAssignee: anna }, { defaultAssignee: anna }, {}], anna.href)).toBe(false);
  });

  it('is true when there is no assignee yet and a category has a default assignee', () => {
    expect(needsAssigneeResolution([{ defaultAssignee: anna }], null)).toBe(true);
  });

  it('is true when a default assignee differs from the current assignee', () => {
    expect(needsAssigneeResolution([{ defaultAssignee: anna }, { defaultAssignee: ben }], anna.href)).toBe(true);
  });
});

describe('needsInitialResolution', () => {
  it('is true for an unassigned work package whose assignee is not settled', () => {
    expect(needsInitialResolution(null, false)).toBe(true);
  });

  it('is false when someone is assigned', () => {
    expect(needsInitialResolution('/api/v3/users/1', false)).toBe(false);
  });

  it('is false once the assignee is settled', () => {
    expect(needsInitialResolution(null, true)).toBe(false);
  });
});
