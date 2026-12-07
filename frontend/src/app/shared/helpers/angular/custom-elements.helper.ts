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

import 'reflect-metadata';
import { Injector, Type } from '@angular/core';
import { debugLog } from 'core-app/shared/helpers/debug_output';
import { createCustomElement, NgElementConfig } from '@angular/elements';

export function registerCustomElement(name:string, component:Type<unknown>, config:NgElementConfig) {
  const wrappedElement = createCustomElement(component, config);
  if (customElements.get(name)) {
    debugLog(`${name} custom element already registered.`);
    return;
  }

  customElements.define(name, wrappedElement);
}

export interface CustomElementRegistration {
  name:string;
  component:Type<unknown>;
}

export interface LazyCustomElementRegistration {
  name:string;
  loadComponent:() => Promise<Type<unknown>>;
}

/**
 * Calls `onSeen` once for each of the given tag names, the moment it's first found
 * in the DOM - either already present right now, or inserted later.
 *
 * Angular bootstrap (and thus any caller of this function) runs exactly once per
 * browser tab - later Turbo navigations swap `document.body` without re-running it
 * (see `turbo-angular-wrapper.ts`) - so the `MutationObserver` here is a correctness
 * requirement, not just an optimization, to catch a tag seen for the first time on
 * a later page.
 */
function watchForTags(names:readonly string[], onSeen:(name:string) => void) {
  const pending = new Set(names);
  const selector = names.join(',');

  const notifyIfPending = (name:string) => {
    if (!pending.has(name)) {
      return;
    }

    pending.delete(name);
    onSeen(name);
  };

  // Takes a `root` so a frame's rescan only searches that frame, not the whole page.
  const scanWithin = (root:Element) => {
    if (root.matches(selector)) {
      notifyIfPending(root.tagName.toLowerCase());
    }

    root
      .querySelectorAll<HTMLElement>(selector)
      .forEach((el) => notifyIfPending(el.tagName.toLowerCase()));
  };

  scanWithin(document.body);

  if (pending.size === 0) {
    return;
  }

  const observer = new MutationObserver((mutations) => {
    mutations.forEach((mutation) => {
      mutation.addedNodes.forEach((node) => {
        if (!(node instanceof HTMLElement)) {
          return;
        }

        notifyIfPending(node.tagName.toLowerCase());
        node
          .querySelectorAll<HTMLElement>(selector)
          .forEach((el) => notifyIfPending(el.tagName.toLowerCase()));
      });
    });

    if (pending.size === 0) {
      observer.disconnect();
    }
  });

  observer.observe(document.body, { childList: true, subtree: true });

  // Backup for the MutationObserver: a Turbo render doesn't always trigger it reliably.
  // Re-scan after these Turbo events too, once the new content is already in the DOM.
  // turbo:load/turbo:render fire on full page visits, so a full-page scan is cheap here.
  const onFullPageEvent = () => {
    if (pending.size === 0) {
      return;
    }

    scanWithin(document.body);

    if (pending.size === 0) {
      stopRescanning();
    }
  };

  // turbo:frame-load fires once per <turbo-frame>, which can happen a lot on one
  // page, so each rescan only looks inside that one frame, not the whole page.
  const onFrameLoad = (event:Event) => {
    if (pending.size === 0 || !(event.target instanceof Element)) {
      return;
    }

    scanWithin(event.target);

    if (pending.size === 0) {
      stopRescanning();
    }
  };

  function stopRescanning() {
    observer.disconnect();
    document.removeEventListener('turbo:load', onFullPageEvent);
    document.removeEventListener('turbo:render', onFullPageEvent);
    document.removeEventListener('turbo:frame-load', onFrameLoad);
  }

  document.addEventListener('turbo:load', onFullPageEvent);
  document.addEventListener('turbo:render', onFullPageEvent);
  document.addEventListener('turbo:frame-load', onFrameLoad);
}

/**
 * Registers only the custom elements actually present in the DOM right now, and
 * defers the rest until they first appear. Most pages only ever render a handful
 * of the given tags, so eagerly wrapping every component in an Angular element
 * (an expensive operation) is unnecessary work on every page load.
 */
export function registerCustomElementsOnDemand(registrations:readonly CustomElementRegistration[], injector:Injector) {
  const byName = new Map(registrations.map((registration) => [registration.name, registration.component]));
  watchForTags([...byName.keys()], (name) => registerCustomElement(name, byName.get(name)!, { injector }));
}

/**
 * Same as {@link registerCustomElementsOnDemand}, but for components whose code
 * isn't loaded yet - `loadComponent` is only called once its tag is actually seen,
 * so the component's own module (and whatever it imports) is fetched and parsed
 * only on pages that use it, instead of being bundled into every page eagerly.
 */
export function registerLazyCustomElementsOnDemand(registrations:readonly LazyCustomElementRegistration[], injector:Injector) {
  const byName = new Map(registrations.map((registration) => [registration.name, registration.loadComponent]));
  watchForTags([...byName.keys()], (name) => {
    void byName.get(name)!().then((component) => registerCustomElement(name, component, { injector }));
  });
}
