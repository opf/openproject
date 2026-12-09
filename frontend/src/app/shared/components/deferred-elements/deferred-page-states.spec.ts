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

import { DeferBlockBehavior, DeferBlockState, TestBed } from '@angular/core/testing';
import { within } from '@testing-library/dom';
import { I18nService } from 'core-app/core/i18n/i18n.service';
import {
  WorkPackageViewPageEntryComponent,
} from 'core-app/features/work-packages/routing/wp-view-page/wp-view-page-entry.component';
import {
  WorkPackageIsolatedQuerySpaceDirective,
} from 'core-app/features/work-packages/directives/query-space/wp-isolated-query-space.directive';

describe('deferred page states', () => {
  const translations:Record<string, string> = {
    'js.ajax.loading': 'Loading…',
    'js.error.deferred_content_loading': 'This part of the page could not be loaded.',
    'js.error.deferred_content_reload': 'Reload page',
  };

  beforeEach(async () => {
    TestBed.overrideComponent(WorkPackageViewPageEntryComponent, { remove: { hostDirectives: [WorkPackageIsolatedQuerySpaceDirective] } });
    await TestBed.configureTestingModule({
      imports: [WorkPackageViewPageEntryComponent],
      providers: [{ provide: I18nService, useValue: { t: (key:string) => translations[key] ?? key } }],
      deferBlockBehavior: DeferBlockBehavior.Manual,
    }).compileComponents();
  });

  const renderState = async (state:DeferBlockState) => {
    const fixture = TestBed.createComponent(WorkPackageViewPageEntryComponent);
    fixture.detectChanges();
    const [deferBlock] = await fixture.getDeferBlocks();
    await deferBlock.render(state);

    return within(fixture.nativeElement as HTMLElement);
  };

  it('offers a reload when the page content fails to load', async () => {
    const view = await renderState(DeferBlockState.Error);

    expect(view.getByRole('alert')).toHaveTextContent('This part of the page could not be loaded.');
    expect(view.getByRole('button', { name: 'Reload page' })).toBeInTheDocument();
  });

  it('shows a loading indicator while the page content loads', async () => {
    const view = await renderState(DeferBlockState.Loading);

    expect(view.getByRole('status', { name: 'Loading…' })).toBeInTheDocument();
  });
});
