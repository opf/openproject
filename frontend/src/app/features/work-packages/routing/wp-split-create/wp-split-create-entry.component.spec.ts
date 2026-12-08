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
import { WorkPackageSplitCreateEntryComponent } from 'core-app/features/work-packages/routing/wp-split-create/wp-split-create-entry.component';
import { defineTestCustomElement } from 'core-app/shared/helpers/angular/custom-element.spec-helper';

describe('WorkPackageSplitCreateEntryComponent as a custom element', () => {
  let originalOpenProject:typeof window.OpenProject;

  beforeEach(async () => {
    originalOpenProject = window.OpenProject;
    window.OpenProject = { pageState: 'pristine' } as typeof window.OpenProject;
    TestBed.overrideComponent(WorkPackageSplitCreateEntryComponent, {
      set: { imports: [], template: '<span class="out">{{ projectIdentifier() ?? "none" }}|{{ type() ?? "none" }}|{{ parentId() ?? "none" }}|{{ resizerClass() }}</span>' },
    });
    await TestBed.configureTestingModule({ imports: [WorkPackageSplitCreateEntryComponent] }).compileComponents();
  });

  afterEach(() => {
    window.OpenProject = originalOpenProject;
  });

  it('reads the inputs from the attributes', async () => {
    const custom = await defineTestCustomElement(WorkPackageSplitCreateEntryComponent, { 'project-identifier': 'demo', type: '3', 'parent-id': '9', 'resizer-class': 'op-split' });

    expect(custom.element.querySelector('.out')).toHaveTextContent('demo|3|9|op-split');
  });

  it('leaves absent optional inputs undefined', async () => {
    const custom = await defineTestCustomElement(WorkPackageSplitCreateEntryComponent, {});

    expect(custom.element.querySelector('.out')).toHaveTextContent('none|none|none|');
  });
});
