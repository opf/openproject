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
import type { TurboBeforeMorphAttributeEvent, TurboBeforeMorphElementEvent, TurboMorphElementEvent } from '@hotwired/turbo';
import type { CollapsibleElement } from '@openproject/primer-view-components/app/components/primer/open_project/collapsible';

const isCollapsible = (node:EventTarget|null):node is CollapsibleElement => node instanceof Element
  && node.matches('collapsible-header, collapsible-section');

const RECORD_SELECTOR = '[data-sortable-lists--item-id-value]';

// Agenda moves answer with morphs of the whole agenda. Open editors survive
// them: Idiomorph still moves a kept element into the server's order by its
// id, but leaves its attributes and children alone.
export default class AgendaController extends Controller<HTMLElement> {
  static targets = ['editor'];

  declare readonly editorTargets:HTMLElement[];

  private readonly collapsedBeforeMorph = new WeakMap<Element, boolean>();

  beforeMorph(event:TurboBeforeMorphElementEvent):void {
    const { target } = event;
    if (!(target instanceof Element)) {
      return;
    }

    // Idiomorph asks the same question before removing an element, then
    // without a new element.
    const removal = (event.detail.newElement as Element|undefined) === undefined;
    if (removal ? this.containsEditor(target) : this.hostsEditor(target)) {
      event.preventDefault();
    } else if (isCollapsible(target)) {
      this.collapsedBeforeMorph.set(target, target.collapsed);
    }
  }

  afterMorph(event:TurboMorphElementEvent):void {
    const { target } = event;
    if (!isCollapsible(target)) {
      return;
    }

    const collapsed = this.collapsedBeforeMorph.get(target);
    this.collapsedBeforeMorph.delete(target);

    if (collapsed !== undefined && collapsed !== target.collapsed) {
      target.collapsed = collapsed;
    }
  }

  // Primer marks an action menu ready once it connects. A morph keeps the
  // menu connected but drops the marker, which the server never renders.
  keepMenuReady(event:TurboBeforeMorphAttributeEvent):void {
    const { attributeName, mutationType } = event.detail;
    if (attributeName === 'data-ready' && mutationType === 'remove'
      && event.target instanceof Element && event.target.matches('action-menu')) {
      event.preventDefault();
    }
  }

  // An editor inside a record the server no longer renders (e.g. a default
  // section deleted along with its last item) goes with that record.
  private containsEditor(element:Element):boolean {
    return this.editorTargets.some((editor) => {
      if (!element.contains(editor)) {
        return false;
      }

      const record = editor.closest(RECORD_SELECTOR);
      return record === null || !element.contains(record);
    });
  }

  private hostsEditor(element:Element):boolean {
    return this.editorTargets.some((editor) => editor === element || editor.parentElement === element);
  }
}
