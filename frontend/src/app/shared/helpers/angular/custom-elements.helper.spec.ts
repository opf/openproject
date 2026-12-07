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

import { Component, Injector } from '@angular/core';
import { TestBed } from '@angular/core/testing';
import { registerCustomElement } from './custom-elements.helper';

// A trivial standalone component just to give createCustomElement() valid
// component metadata to reflect on - its selector and template are irrelevant,
// since the tests register it under their own, unrelated custom element names.
@Component({ selector: 'op-test-stub-component', template: '', standalone: true })
class StubComponent {}

describe('registerCustomElement', () => {
  let injector:Injector;

  beforeEach(async () => {
    await TestBed.configureTestingModule({}).compileComponents();
    injector = TestBed.inject(Injector);
  });

  it('defines the tag as a custom element', () => {
    registerCustomElement('op-test-define-a', StubComponent, { injector });

    expect(customElements.get('op-test-define-a')).toBeDefined();
  });

  it('does not throw when called again for an already-registered tag', () => {
    registerCustomElement('op-test-define-b', StubComponent, { injector });

    expect(() => registerCustomElement('op-test-define-b', StubComponent, { injector })).not.toThrow();
  });
});
