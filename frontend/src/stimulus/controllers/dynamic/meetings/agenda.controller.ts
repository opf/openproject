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
import { hasUnsavedChanges } from '../../../helpers/meetings-helpers';

const isCollapsible = (node:EventTarget|null):node is CollapsibleElement => node instanceof Element
  && node.matches('collapsible-header, collapsible-section');

const isSectionRename = (detail:unknown):detail is { id:string; title:string } => typeof detail === 'object'
  && detail !== null
  && typeof (detail as { id?:unknown }).id === 'string'
  && typeof (detail as { title?:unknown }).title === 'string';

export default class AgendaController extends Controller<HTMLElement> {
  private readonly collapsedBeforeMorph = new WeakMap<Element, boolean>();

  private discardConfirmed = false;

  private abortController:AbortController|null = null;

  connect():void {
    this.abortController = new AbortController();
    const { signal } = this.abortController;

    this.element.addEventListener('turbo:before-morph-element', (event) => this.beforeMorph(event), { signal });
    this.element.addEventListener('turbo:before-morph-attribute', (event) => this.keepMenuReady(event), { signal });
    this.element.addEventListener('turbo:morph-element', (event) => this.afterMorph(event), { signal });
  }

  disconnect():void {
    this.abortController?.abort();
    this.abortController = null;
  }

  // A move answers with a morph of the agenda and a redraw of the meeting
  // header, which close open editors anywhere on the meeting page.
  confirmMove(event:Event):void {
    if (!hasUnsavedChanges(this.meetingPage)) {
      return;
    }

    if (window.confirm(I18n.t('js.text_are_you_sure_to_cancel'))) {
      this.discardConfirmed = true;
    } else {
      event.preventDefault();
    }
  }

  // The server signals once a move's response has closed the open editors. A
  // no-op or a failed request closes none, so the page stays edited until then.
  resetAfterReconcile():void {
    if (this.discardConfirmed) {
      this.discardConfirmed = false;
      window.OpenProject.pageState = 'pristine';
    }
  }

  // The section header is replaced on its own, so the sortable-lists names of
  // the section and its item list would otherwise keep the old title until
  // the next morph of the agenda.
  renameSection(event:Event):void {
    const { detail } = event as CustomEvent<unknown>;
    if (!isSectionRename(detail)) {
      return;
    }

    const id = CSS.escape(detail.id);
    this.element
      .querySelector(`[data-sortable-lists--item-type-value="meeting_section"][data-sortable-lists--item-id-value="${id}"]`)
      ?.setAttribute('data-sortable-lists--item-label-value', detail.title);
    this.element
      .querySelector(`[data-sortable-lists--list-type-value="meeting_agenda_item"][data-sortable-lists--list-id-value="${id}"]`)
      ?.setAttribute('data-sortable-lists--list-name-value', detail.title);
  }

  private beforeMorph(event:TurboBeforeMorphElementEvent):void {
    if (isCollapsible(event.target)) {
      this.collapsedBeforeMorph.set(event.target, event.target.collapsed);
    }
  }

  private afterMorph(event:TurboMorphElementEvent):void {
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

  private get meetingPage():HTMLElement {
    return this.element.closest<HTMLElement>('[data-controller~="meetings--submit"]') ?? this.element;
  }

  // Primer marks an action menu ready once it connects. A morph keeps the
  // menu connected but drops the marker, which the server never renders.
  private keepMenuReady(event:TurboBeforeMorphAttributeEvent):void {
    const { attributeName, mutationType } = event.detail;
    if (attributeName === 'data-ready' && mutationType === 'remove'
      && event.target instanceof Element && event.target.matches('action-menu')) {
      event.preventDefault();
    }
  }
}
