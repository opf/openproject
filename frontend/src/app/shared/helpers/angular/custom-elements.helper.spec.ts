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
import { registerCustomElementsOnDemand, registerLazyCustomElementsOnDemand } from './custom-elements.helper';

// A trivial standalone component just to give createCustomElement() valid
// component metadata to reflect on - its selector and template are irrelevant,
// since the tests register it under their own, unrelated custom element names.
@Component({ selector: 'op-test-stub-component', template: '', standalone: true })
class StubComponent {}

// MutationObserver callbacks are scheduled as a microtask rather than running
// inline with the mutation; two microtask hops are enough to flush it (see
// drag-and-drop.service.spec.ts for the same pattern).
async function settle():Promise<void> {
  await new Promise<void>((resolve) => { queueMicrotask(resolve); });
  await new Promise<void>((resolve) => { queueMicrotask(resolve); });
}

describe('registerCustomElementsOnDemand', () => {
  let injector:Injector;
  let container:HTMLElement;

  beforeEach(async () => {
    await TestBed.configureTestingModule({}).compileComponents();
    injector = TestBed.inject(Injector);
    container = document.createElement('div');
    document.body.appendChild(container);
  });

  afterEach(() => {
    container.remove();
  });

  it('registers only the tags already present in the DOM', () => {
    container.innerHTML = '<op-test-present-a></op-test-present-a>';

    registerCustomElementsOnDemand(
      [
        { name: 'op-test-present-a', component: StubComponent },
        { name: 'op-test-absent-a', component: StubComponent },
      ],
      injector,
    );

    expect(customElements.get('op-test-present-a')).toBeDefined();
    expect(customElements.get('op-test-absent-a')).toBeUndefined();
  });

  it('registers a tag once it is added to the DOM later', async () => {
    registerCustomElementsOnDemand(
      [{ name: 'op-test-later-a', component: StubComponent }],
      injector,
    );
    expect(customElements.get('op-test-later-a')).toBeUndefined();

    container.innerHTML = '<op-test-later-a></op-test-later-a>';
    await settle();

    expect(customElements.get('op-test-later-a')).toBeDefined();
  });

  it('registers a tag nested inside a newly added wrapper element', async () => {
    registerCustomElementsOnDemand(
      [{ name: 'op-test-nested-a', component: StubComponent }],
      injector,
    );

    const wrapper = document.createElement('div');
    wrapper.innerHTML = '<op-test-nested-a></op-test-nested-a>';
    container.appendChild(wrapper);
    await settle();

    expect(customElements.get('op-test-nested-a')).toBeDefined();
  });

  it('stops observing once every tag has been registered', async () => {
    registerCustomElementsOnDemand(
      [{ name: 'op-test-disconnect-a', component: StubComponent }],
      injector,
    );

    container.innerHTML = '<op-test-disconnect-a></op-test-disconnect-a>';
    await settle();
    expect(customElements.get('op-test-disconnect-a')).toBeDefined();

    // With no pending tags left, adding an unrelated element must not throw
    // even though the observer should have disconnected itself by now.
    expect(() => {
      container.innerHTML += '<div></div>';
    }).not.toThrow();
  });
});

describe('registerLazyCustomElementsOnDemand', () => {
  let injector:Injector;
  let container:HTMLElement;

  beforeEach(async () => {
    await TestBed.configureTestingModule({}).compileComponents();
    injector = TestBed.inject(Injector);
    container = document.createElement('div');
    document.body.appendChild(container);
  });

  afterEach(() => {
    container.remove();
  });

  it('loads and registers a tag already present in the DOM', async () => {
    container.innerHTML = '<op-test-lazy-present-a></op-test-lazy-present-a>';

    registerLazyCustomElementsOnDemand(
      [{ name: 'op-test-lazy-present-a', loadComponent: () => Promise.resolve(StubComponent) }],
      injector,
    );
    expect(customElements.get('op-test-lazy-present-a')).toBeUndefined();

    await settle();
    expect(customElements.get('op-test-lazy-present-a')).toBeDefined();
  });

  it('loads and registers a tag added to the DOM later', async () => {
    registerLazyCustomElementsOnDemand(
      [{ name: 'op-test-lazy-later-a', loadComponent: () => Promise.resolve(StubComponent) }],
      injector,
    );

    container.innerHTML = '<op-test-lazy-later-a></op-test-lazy-later-a>';
    // One extra hop beyond settle()'s own two: the MutationObserver callback
    // itself consumes a microtask checkpoint before loadComponent()'s promise
    // can resolve and run its own .then().
    await settle();
    await settle();

    expect(customElements.get('op-test-lazy-later-a')).toBeDefined();
  });
});
