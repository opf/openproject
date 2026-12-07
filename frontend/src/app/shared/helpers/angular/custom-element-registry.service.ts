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

import { Injectable, Injector, Type, inject } from '@angular/core';
import { registerCustomElement } from 'core-app/shared/helpers/angular/custom-elements.helper';

export interface CustomElementRegistration {
  name:string;
  component:Type<unknown>;
}

export interface LazyCustomElementRegistration {
  name:string;
  loadComponent:() => Promise<Type<unknown>>;
}

/**
 * Holds the list of known `opce-*` tags and wraps/registers one as an Angular
 * custom element the moment it's actually needed - called by the
 * `angular-component` Stimulus controller once its tag appears on the page,
 * rather than wrapping all of them upfront on every page load.
 */
@Injectable({ providedIn: 'root' })
export class CustomElementRegistryService {
  private readonly injector = inject(Injector);

  private readonly eager = new Map<string, Type<unknown>>();

  private readonly lazy = new Map<string, () => Promise<Type<unknown>>>();

  public registerEager(registrations:readonly CustomElementRegistration[]):void {
    registrations.forEach((registration) => this.eager.set(registration.name, registration.component));
  }

  public registerLazy(registrations:readonly LazyCustomElementRegistration[]):void {
    registrations.forEach((registration) => this.lazy.set(registration.name, registration.loadComponent));
  }

  public registerIfKnown(tagName:string):void {
    const component = this.eager.get(tagName);
    if (component) {
      registerCustomElement(tagName, component, { injector: this.injector });
      return;
    }

    const loadComponent = this.lazy.get(tagName);
    if (loadComponent) {
      void loadComponent().then((component) => registerCustomElement(tagName, component, { injector: this.injector }));
    }
  }
}
