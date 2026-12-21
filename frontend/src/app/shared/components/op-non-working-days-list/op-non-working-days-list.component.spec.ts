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

import { CUSTOM_ELEMENTS_SCHEMA } from '@angular/core';
import { TestBed } from '@angular/core/testing';
import { of } from 'rxjs';
import { defineTestCustomElement, TestCustomElement } from 'core-app/shared/helpers/angular/custom-element.spec-helper';
import { I18nService } from 'core-app/core/i18n/i18n.service';
import { DayResourceService } from 'core-app/core/state/days/day.service';
import { ToastService } from 'core-app/shared/components/toaster/toast.service';
import { OpNonWorkingDaysListComponent } from './op-non-working-days-list.component';

describe('OpNonWorkingDaysListComponent as a custom element', () => {
  let custom:TestCustomElement;

  const hiddenInputs = () => Array.from(custom.element.querySelectorAll<HTMLInputElement>('input[type="hidden"]'))
    .map((input) => [input.name, input.value]);

  const setup = async (attributes:Record<string, string|null>) => {
    TestBed.configureTestingModule({
      declarations: [OpNonWorkingDaysListComponent],
      schemas: [CUSTOM_ELEMENTS_SCHEMA],
      providers: [
        { provide: I18nService, useValue: { t: (key:string) => key, locale: 'en' } },
        { provide: DayResourceService, useValue: { requireNonWorkingYear$: () => of([]) } },
        { provide: ToastService, useValue: {} },
      ],
    });
    custom = await defineTestCustomElement(OpNonWorkingDaysListComponent, attributes);
  };

  it('renders the modified non working days from the JSON attribute', async () => {
    await setup({
      'modified-non-working-days': JSON.stringify([
        { id: null, name: 'Company day', date: '2026-12-24' },
        { id: '5', name: 'Old day', date: '2026-12-25', _destroy: true },
      ]),
    });

    expect(hiddenInputs()).toEqual([
      ['settings[non_working_days_attributes][2026-12-24][date]', '2026-12-24'],
      ['settings[non_working_days_attributes][2026-12-24][name]', 'Company day'],
      ['settings[non_working_days_attributes][5][id]', '5'],
      ['settings[non_working_days_attributes][5][_destroy]', 'true'],
    ]);
  });

  it('renders no hidden inputs without the attribute', async () => {
    await setup({});

    expect(hiddenInputs()).toEqual([]);
  });
});
