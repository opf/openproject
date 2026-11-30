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
import { CookieService } from 'ngx-cookie-service';
import { vi } from 'vitest';
import { defineTestCustomElement, TestCustomElement } from 'core-app/shared/helpers/angular/custom-element.spec-helper';
import { I18nService } from 'core-app/core/i18n/i18n.service';
import { StorageLoginButtonComponent } from './storage-login-button.component';
import { IStorageLoginInput } from './storage-login-input';
import { nextcloud, oneDrive } from 'core-app/shared/components/storages/storages-constants.const';

const login:IStorageLoginInput = {
  storageId: 7,
  storageType: nextcloud,
  authorizationLink: { href: '#authorize?x=1', title: 'Authorize' },
};

describe('StorageLoginButtonComponent as a custom element', () => {
  const set = vi.fn();
  let custom:TestCustomElement;

  beforeEach(async () => {
    set.mockReset();
    TestBed.configureTestingModule({
      providers: [
        {
          provide: I18nService,
          useValue: { t: (key:string, args?:{ storageType:string }) => (args ? `${key}:${args.storageType}` : key) },
        },
        { provide: CookieService, useValue: { set } },
      ],
    });
    custom = await defineTestCustomElement(StorageLoginButtonComponent, { input: JSON.stringify(login) });
  });

  const label = () => custom.element.querySelector('button span')?.textContent;

  it('labels the button from the parsed input attribute', () => {
    expect(label()).toContain('js.storages.login:');
    expect(label()).toContain('js.storages.types.nextcloud');
  });

  it('follows a changed input attribute', async () => {
    await custom.set('input', JSON.stringify({ ...login, storageType: oneDrive }));

    expect(label()).toContain('js.storages.types.one_drive');
  });

  it('stores the integration id of the parsed input when logging in', () => {
    custom.element.querySelector('button')!.click();

    expect(set).toHaveBeenCalledWith(
      expect.stringMatching(/^oauth_state_/),
      expect.stringContaining('"integrationId":7'),
      expect.anything(),
    );
  });
});
