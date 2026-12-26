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

import { compareProjects } from './compare-projects';

describe('compareProjects', () => {
  const names = () => [
    { id: 1, name: 'Zebra' },
    { id: 2, name: 'My space' },
    { id: 3, name: 'Apollo' },
  ].sort(compareProjects).map((project) => project.name);

  afterEach(() => document.head.querySelector('meta[name="pinned_project"]')?.remove());

  it('sorts by name', () => {
    expect(names()).toEqual(['Apollo', 'My space', 'Zebra']);
  });

  it('puts the pinned project first', () => {
    const meta = document.createElement('meta');
    meta.name = 'pinned_project';
    meta.content = '2';
    document.head.append(meta);

    expect(names()).toEqual(['My space', 'Apollo', 'Zebra']);
  });
});
