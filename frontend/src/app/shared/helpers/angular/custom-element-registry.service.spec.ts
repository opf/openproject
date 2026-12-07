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

import { Component } from '@angular/core';
import { TestBed } from '@angular/core/testing';
import { CustomElementRegistryService } from './custom-element-registry.service';

// A trivial standalone component just to give createCustomElement() valid
// component metadata to reflect on - its selector and template are irrelevant,
// since the tests register it under their own, unrelated custom element names.
@Component({ selector: 'op-test-stub-component', template: '', standalone: true })
class StubComponent {}

describe('CustomElementRegistryService', () => {
  let service:CustomElementRegistryService;

  beforeEach(() => {
    service = TestBed.inject(CustomElementRegistryService);
  });

  it('registers an eager tag when it is known', () => {
    service.registerEager([{ name: 'op-test-registry-eager-a', component: StubComponent }]);

    service.registerIfKnown('op-test-registry-eager-a');

    expect(customElements.get('op-test-registry-eager-a')).toBeDefined();
  });

  it('does nothing for a tag it does not know about', () => {
    expect(() => service.registerIfKnown('op-test-registry-unknown-a')).not.toThrow();
    expect(customElements.get('op-test-registry-unknown-a')).toBeUndefined();
  });

  it('loads and registers a lazy tag when it is known', async () => {
    service.registerLazy([{ name: 'op-test-registry-lazy-a', loadComponent: () => Promise.resolve(StubComponent) }]);

    service.registerIfKnown('op-test-registry-lazy-a');
    expect(customElements.get('op-test-registry-lazy-a')).toBeUndefined();

    await new Promise<void>((resolve) => { queueMicrotask(resolve); });
    await new Promise<void>((resolve) => { queueMicrotask(resolve); });

    expect(customElements.get('op-test-registry-lazy-a')).toBeDefined();
  });

  it('is idempotent when asked to register the same tag twice', () => {
    service.registerEager([{ name: 'op-test-registry-idempotent-a', component: StubComponent }]);

    service.registerIfKnown('op-test-registry-idempotent-a');

    expect(() => service.registerIfKnown('op-test-registry-idempotent-a')).not.toThrow();
  });
});
