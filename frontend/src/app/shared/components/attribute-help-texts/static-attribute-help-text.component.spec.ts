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
import { vi } from 'vitest';
import { defineTestCustomElement, TestCustomElement } from 'core-app/shared/helpers/angular/custom-element.spec-helper';
import { I18nService } from 'core-app/core/i18n/i18n.service';
import { OpModalService } from 'core-app/shared/components/modal/modal.service';
import { StaticAttributeHelpTextComponent } from './static-attribute-help-text.component';
import { StaticAttributeHelpTextModalComponent } from './static-attribute-help-text.modal';

describe('StaticAttributeHelpTextComponent as a custom element', () => {
  const show = vi.fn();
  let custom:TestCustomElement;

  beforeEach(async () => {
    show.mockReset();
    TestBed.configureTestingModule({
      providers: [
        { provide: I18nService, useValue: { t: (key:string) => key } },
        { provide: OpModalService, useValue: { show } },
      ],
    });
    custom = await defineTestCustomElement(StaticAttributeHelpTextComponent, {
      'help-title': 'Project folder',
      content: 'Choose a folder',
    });
  });

  it('opens the modal with the title and content attributes', () => {
    custom.element.querySelector<HTMLElement>('[data-test-selector="static-attribute-help-text--icon"]')!.click();

    expect(show).toHaveBeenCalledWith(
      StaticAttributeHelpTextModalComponent,
      expect.anything(),
      { title: 'Project folder', content: 'Choose a folder' },
    );
  });

  it('uses changed attributes', async () => {
    await custom.set('help-title', 'Other');
    await custom.set('content', 'Other content');
    custom.element.querySelector<HTMLElement>('[data-test-selector="static-attribute-help-text--icon"]')!.click();

    expect(show).toHaveBeenCalledWith(
      StaticAttributeHelpTextModalComponent,
      expect.anything(),
      { title: 'Other', content: 'Other content' },
    );
  });
});
