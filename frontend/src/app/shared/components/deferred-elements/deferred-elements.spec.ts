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
import { ConfigurationService } from 'core-app/core/config/configuration.service';
import { defineTestCustomElement } from 'core-app/shared/helpers/angular/custom-element.spec-helper';
import {
  DeferredBurndownChartComponent,
  DeferredWpEmbeddedGraphComponent,
} from 'core-app/shared/components/deferred-elements/deferred-elements';

const i18nStub = {
  locale: 'en',
  t: (key:string) => ({ 'js.work_packages.no_results.title': 'No results' } as Record<string, string>)[key] ?? key,
};

describe('DeferredBurndownChartComponent as a custom element', () => {
  beforeEach(async () => {
    await TestBed.configureTestingModule({
      providers: [
        { provide: I18nService, useValue: i18nStub },
        { provide: ConfigurationService, useValue: { isTimezoneSet: () => true, timezone: () => 'UTC', dateFormatPresent: () => false } },
      ],
    }).compileComponents();
  });

  it('renders the chart empty state without the chart-data attribute', async () => {
    const custom = await defineTestCustomElement(DeferredBurndownChartComponent, {});

    await expect.poll(() => custom.element.querySelector('op-burndown-chart')).not.toBeNull();
    expect(custom.element.querySelector('canvas')).toBeNull();
  });
});

describe('DeferredWpEmbeddedGraphComponent', () => {
  beforeEach(async () => {
    await TestBed.configureTestingModule({
      imports: [DeferredWpEmbeddedGraphComponent],
      providers: [{ provide: I18nService, useValue: i18nStub }],
      deferBlockBehavior: DeferBlockBehavior.Manual,
    }).compileComponents();
  });

  it('shows no results for an empty query that finished before the chart rendered', async () => {
    const fixture = TestBed.createComponent(DeferredWpEmbeddedGraphComponent);
    fixture.componentRef.setInput('datasets', []);
    fixture.detectChanges();
    fixture.componentRef.setInput('datasets', []);
    fixture.detectChanges();

    const [deferBlock] = await fixture.getDeferBlocks();
    await deferBlock.render(DeferBlockState.Complete);

    expect(within(fixture.nativeElement as HTMLElement).getByRole('heading', { name: 'No results', level: 4 })).toBeInTheDocument();
  });

  it('shows no empty state before the query has finished', async () => {
    const fixture = TestBed.createComponent(DeferredWpEmbeddedGraphComponent);
    fixture.componentRef.setInput('datasets', []);
    fixture.detectChanges();

    const [deferBlock] = await fixture.getDeferBlocks();
    await deferBlock.render(DeferBlockState.Complete);

    expect(within(fixture.nativeElement as HTMLElement).queryByRole('heading', { name: 'No results' })).toBeNull();
  });
});
