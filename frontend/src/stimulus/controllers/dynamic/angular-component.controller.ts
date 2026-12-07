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

import { Controller } from '@hotwired/stimulus';
import { useAngularServices, type ServiceKey } from 'core-stimulus/mixins/use-angular-services';
import type { CustomElementRegistryService } from 'core-app/shared/helpers/angular/custom-element-registry.service';

/**
 * Marks an `opce-*` tag as hosting an Angular component and asks Angular to wrap
 * and register it, the moment this controller connects - which Stimulus already
 * does reliably for every way an element can enter the page (initial load, a
 * Turbo Frame/Stream render, or plain DOM insertion), so this piggybacks on that
 * instead of watching the DOM for `opce-*` tags ourselves.
 */
export default class AngularComponentController extends Controller<HTMLElement> {
  static services:ServiceKey[] = ['customElementRegistry'];

  declare customElementRegistry:CustomElementRegistryService;

  initialize() {
    useAngularServices(this);
  }

  servicesConnected() {
    this.customElementRegistry.registerIfKnown(this.element.tagName.toLowerCase());
  }
}
