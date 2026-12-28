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
import type { TurboBeforeMorphAttributeEvent } from '@hotwired/turbo';

// Attributes that Primer custom elements set on themselves at runtime and the
// server never renders, so a Turbo morph would strip them on every poll.
const primerRuntimeAttributes:Record<string, string> = {
  // The menu overlay writes its position, stripping it would move an open menu
  // back to its unpositioned spot.
  'anchored-position': 'style',
  // Set once the menu has connected, stripping it breaks Primer's ready-state handling.
  'action-menu': 'data-ready',
};

export default class SemanticIndexBoxController extends Controller<HTMLElement> {
  private abortController:AbortController|null = null;

  connect():void {
    this.abortController = new AbortController();
    this.element.addEventListener(
      'turbo:before-morph-attribute',
      (event) => this.keepPrimerState(event),
      { signal: this.abortController.signal },
    );
  }

  disconnect():void {
    this.abortController?.abort();
    this.abortController = null;
  }

  private keepPrimerState(event:TurboBeforeMorphAttributeEvent):void {
    const { attributeName, mutationType } = event.detail;
    if (mutationType !== 'remove' || !(event.target instanceof Element)) {
      return;
    }

    if (primerRuntimeAttributes[event.target.localName] === attributeName) {
      event.preventDefault();
    }
  }
}
