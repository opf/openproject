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

import { addTurboGlobalListeners } from './turbo-global-listeners';

describe('addTurboGlobalListeners — OPCE custom element morph guard', () => {
  class UnmarkedListenerElement extends HTMLElement {}

  class MarkedListenerElement extends HTMLElement {
    static readonly opAttributeInputs = true;
    static readonly observedAttributes = ['name'];
  }

  customElements.define('opce-test-listener-unmarked', UnmarkedListenerElement);
  customElements.define('opce-test-listener-marked', MarkedListenerElement);

  let controller:AbortController;

  beforeEach(() => {
    controller = new AbortController();
    addTurboGlobalListeners(document, controller.signal);
  });

  afterEach(() => {
    controller.abort();
    document.body.innerHTML = '';
  });

  function beforeMorph(element:Element, newElement?:Element):boolean {
    return element.dispatchEvent(new CustomEvent('turbo:before-morph-element', {
      bubbles: true,
      cancelable: true,
      detail: { currentElement: element, newElement },
    }));
  }

  function parse(html:string):HTMLElement {
    const template = document.createElement('template');
    template.innerHTML = html;
    return template.content.firstElementChild as HTMLElement;
  }

  function appendElement(tagName:string):HTMLElement {
    const element = document.createElement(tagName);
    document.body.append(element);
    return element;
  }

  it('prevents morphing of defined unmarked OPCE-* elements', () => {
    const element = appendElement('opce-test-listener-unmarked');

    const notCancelled = beforeMorph(element, document.createElement('opce-test-listener-unmarked'));

    expect(notCancelled).toBe(false);
  });

  it('allows removing unmarked OPCE-* elements', () => {
    const element = appendElement('opce-test-listener-unmarked');

    const notCancelled = beforeMorph(element);

    expect(notCancelled).toBe(true);
  });

  it('refreshes attributes of marked elements while preventing the morph', () => {
    const element = appendElement('opce-test-listener-marked');
    element.setAttribute('name', 'old');
    const next = document.createElement('opce-test-listener-marked');
    next.setAttribute('name', 'new');

    const notCancelled = beforeMorph(element, next);

    expect(notCancelled).toBe(false);
    expect(element.getAttribute('name')).toBe('new');
  });

  it('does not prevent removal of marked elements', () => {
    const element = appendElement('opce-test-listener-marked');

    const notCancelled = beforeMorph(element);

    expect(notCancelled).toBe(true);
  });

  it('leaves OPCE-* elements morphable until their class is defined', () => {
    const element = appendElement('opce-test-listener-undefined');

    const notCancelled = beforeMorph(element, document.createElement('opce-test-listener-undefined'));

    expect(notCancelled).toBe(true);
  });

  it('leaves plain elements morphable', () => {
    const element = appendElement('div');

    const notCancelled = beforeMorph(element, parse('<div></div>'));

    expect(notCancelled).toBe(true);
  });
});

describe('addTurboGlobalListeners — snapshot caching', () => {
  let controller:AbortController;

  beforeEach(() => {
    controller = new AbortController();
    addTurboGlobalListeners(document, controller.signal);
  });

  afterEach(() => {
    controller.abort();
    document.body.innerHTML = '';
  });

  it('hides the global loading indicator before the page is cached', () => {
    document.body.innerHTML = '<div id="global-loading-indicator"></div>';

    document.dispatchEvent(new CustomEvent('turbo:before-cache'));

    expect(document.querySelector<HTMLElement>('#global-loading-indicator')).not.toBeVisible();
  });
});
