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
import { computePosition, flip, offset, shift } from '@floating-ui/dom';
import { debounce, escape, escapeRegExp } from 'lodash-es';
import { debugLog } from 'core-app/shared/helpers/debug_output';

interface Person {
  id:number;
  name:string;
}

const MENTION = /(?:^|\s)@([^@\n]{0,40})$/;

/** Offers people after typing "@" in a plain text field, and submits those picked as mentions. */
export default class MentionsController extends Controller<HTMLElement> {
  static targets = ['input'];

  static values = { url: String };

  declare readonly inputTarget:HTMLTextAreaElement;
  declare readonly urlValue:string;

  private readonly picked = new Map<string, number>();
  private people:Person[] = [];
  private active = 0;
  private list:HTMLElement;
  private abortController:AbortController;
  private readonly search = debounce(() => { void this.offer(); }, 150);

  connect():void {
    this.list = this.buildList();
    this.element.append(this.list);

    this.abortController = new AbortController();
    const { signal } = this.abortController;
    this.inputTarget.addEventListener('input', this.search, { signal });
    this.inputTarget.addEventListener('blur', () => this.close(), { signal });
    // Before Enter adds a line, or Escape closes what the field is in.
    this.element.addEventListener('keydown', (event) => this.navigate(event), { signal, capture: true });
    this.inputTarget.form?.addEventListener('formdata', (event) => this.submitMentions(event), { signal });
    this.inputTarget.form?.addEventListener('reset', () => this.picked.clear(), { signal });
  }

  disconnect():void {
    this.search.cancel();
    this.abortController.abort();
    this.list.remove();
  }

  start():void {
    const { value, selectionStart, selectionEnd } = this.inputTarget;
    const separator = /\S$/.test(value.slice(0, selectionStart)) ? ' ' : '';

    this.inputTarget.focus();
    this.inputTarget.setRangeText(`${separator}@`, selectionStart, selectionEnd, 'end');
    void this.offer();
  }

  private get query():string|null {
    const { value, selectionStart } = this.inputTarget;

    return MENTION.exec(value.slice(0, selectionStart))?.[1] ?? null;
  }

  private async offer():Promise<void> {
    const { query } = this;
    const people = query === null ? [] : await this.fetchPeople(query);
    // Typing went on in the meantime.
    if (query !== this.query) { return; }

    this.people = people;
    this.active = 0;
    if (people.length > 0 && document.activeElement === this.inputTarget) {
      this.open();
    } else {
      this.close();
    }
  }

  private async fetchPeople(query:string):Promise<Person[]> {
    const url = new URL(this.urlValue, window.location.origin);
    url.searchParams.set('query', query.trim());
    const { workPackageId, journalId } = this.element.dataset;
    if (workPackageId) { url.searchParams.set('work_package_id', workPackageId); }
    if (journalId) { url.searchParams.set('journal_id', journalId); }
    if (this.element.querySelector('input[name$="[restricted]"]:checked')) { url.searchParams.set('restricted', 'true'); }

    try {
      const response = await fetch(url, { headers: { Accept: 'application/json' } });

      return response.ok ? await response.json() as Person[] : [];
    } catch (error) {
      debugLog('Failed to load people to mention', error);
      return [];
    }
  }

  private navigate(event:KeyboardEvent):void {
    if (event.isComposing || event.ctrlKey || event.metaKey || !this.isOpen) { return; }

    const actions:Record<string, () => void> = {
      ArrowDown: () => this.activate(this.active + 1),
      ArrowUp: () => this.activate(this.active - 1),
      Enter: () => this.pick(this.people[this.active]),
      Tab: () => this.pick(this.people[this.active]),
      Escape: () => this.close(),
    };
    const action = actions[event.key];
    if (!action) { return; }

    event.preventDefault();
    event.stopPropagation();
    action();
  }

  private pick({ id, name }:Person):void {
    const { value, selectionStart } = this.inputTarget;
    const start = value.slice(0, selectionStart).lastIndexOf('@');

    this.inputTarget.setRangeText(`@${name} `, start, selectionStart, 'end');
    this.picked.set(name, id);
    this.close();
    this.inputTarget.focus();
  }

  private submitMentions({ formData }:FormDataEvent):void {
    if (this.picked.size === 0) { return; }

    const names = Array.from(this.picked.keys()).sort((a, b) => b.length - a.length);
    const pattern = new RegExp(`@(${names.map(escapeRegExp).join('|')})`, 'g');
    const { name: field } = this.inputTarget;
    const text = (formData.get(field) as string).replace(pattern, (_, name:string) => {
      const label = escape(`@${name}`);

      return `<mention class="mention" data-id="${this.picked.get(name)}" data-type="user" data-text="${label}">${label}</mention>`;
    });
    formData.set(field, text);
  }

  private get isOpen():boolean {
    return this.list.matches(':popover-open');
  }

  private open():void {
    this.list.replaceChildren(...this.people.map((person, index) => this.buildOption(person, index)));
    this.list.showPopover();
    this.inputTarget.setAttribute('aria-expanded', 'true');
    this.activate(0);

    void computePosition(this.inputTarget, this.list, {
      strategy: 'fixed',
      placement: 'bottom-start',
      middleware: [offset(4), flip(), shift({ padding: 8 })],
    }).then(({ x, y }) => Object.assign(this.list.style, { left: `${x}px`, top: `${y}px` }));
  }

  private close():void {
    this.list.hidePopover();
    this.inputTarget.removeAttribute('aria-expanded');
    this.inputTarget.removeAttribute('aria-activedescendant');
  }

  private activate(index:number):void {
    this.active = (index + this.people.length) % this.people.length;
    Array.from(this.list.children).forEach((option, at) => { option.ariaSelected = String(at === this.active); });
    this.inputTarget.setAttribute('aria-activedescendant', this.list.children[this.active].id);
  }

  private buildList():HTMLElement {
    const list = document.createElement('div');
    list.id = `planner-mentions-${crypto.getRandomValues(new Uint32Array(1))[0]}`;
    list.className = 'planner-mentions';
    list.popover = 'manual';
    list.role = 'listbox';
    list.dataset.testSelector = 'planner-mentions';
    this.inputTarget.setAttribute('aria-controls', list.id);
    this.inputTarget.setAttribute('aria-autocomplete', 'list');

    return list;
  }

  private buildOption(person:Person, index:number):HTMLElement {
    const option = document.createElement('div');
    option.id = `${this.list.id}-${index}`;
    option.role = 'option';
    option.textContent = person.name;
    // Keeps the focus in the field.
    option.addEventListener('mousedown', (event) => event.preventDefault());
    option.addEventListener('click', () => this.pick(person));

    return option;
  }
}
