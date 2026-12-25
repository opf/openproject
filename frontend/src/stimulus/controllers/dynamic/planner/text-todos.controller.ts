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
import { autoUpdate, computePosition, flip, offset, Placement, ReferenceElement, shift } from '@floating-ui/dom';
import { checkIconData, plusIconData, toDOMString } from '@openproject/octicons-angular';
import { FetchRequest } from '@rails/request.js';
import { debounce, uniqBy } from 'lodash-es';
import { debugLog } from 'core-app/shared/helpers/debug_output';
import { performTurboStreamRequest, withProgressBar } from 'core-stimulus/helpers/request-helpers';
import { showErrorToast } from 'core-stimulus/helpers/toast-helpers';
import type { ICKEditorInstance } from 'core-app/shared/components/editor/components/ckeditor/ckeditor.types';
import { TextAnchor, TextIndex } from './text-anchor';
import { DRAFT, TextEditing } from './text-editing';

interface TextTodo extends TextAnchor {
  id:number;
  subject:string;
  done:boolean;
  url:string;
  avatar:string;
  preview:string;
  place:'description'|'comment';
  journalId:number|null;
}

interface AnnotatedText {
  element:HTMLElement;
  workPackageId:string;
  place:TextTodo['place'];
  journalId:number|null;
  editor?:ICKEditorInstance;
}

interface Draft {
  text:AnnotatedText;
  anchor:TextAnchor;
  range:Range;
  pin:HTMLElement;
  editing?:TextEditing;
}

const REQUESTED_TODO = 'planner_todo';
const HIGHLIGHT = 'planner-text-todo';
const FRAME_ID = 'planner-text-todo';
const CHANGED_EVENT = 'op-dispatched:planner-text-todos-changed';
const DESCRIPTION = '.inline-edit--container.description';
const DESCRIPTION_TEXT = '.read-value--html';
const COMMENT = '[data-anchor-comment-id]';
const COMMENT_TEXT = '.work-packages-activities-tab-journals-item-component--journal-notes-body .op-uc-container:not(.ck-content)';
const EDITED_TEXT = '.ck-editor__editable_inline';
const CANCEL_EDITING = '.inplace-edit--control--cancel, a[href*="/cancel_edit"]';

const keyOf = ({ workPackageId, place, journalId }:AnnotatedText) => [workPackageId, place, journalId].join(':');
const samePassage = (a:Range, b:Range) => (
  a.compareBoundaryPoints(Range.START_TO_START, b) === 0 && a.compareBoundaryPoints(Range.END_TO_END, b) === 0
);

/**
 * Marks the passages of descriptions and comments that the user has to-dos for, and offers to create a
 * to-do from selected text, also while the text is edited. Highlights are painted by the browser and the
 * markers contain no text, so neither ends up in the text itself.
 */
export default class TextTodosController extends Controller<HTMLElement> {
  static targets = ['composer'];

  static values = {
    listUrl: String,
    maxLength: Number,
    contextLength: Number,
  };

  declare readonly composerTarget:HTMLFormElement;
  declare readonly listUrlValue:string;
  declare readonly maxLengthValue:number;
  declare readonly contextLengthValue:number;

  // Null for work packages that can't have to-dos, such as to-dos themselves.
  private readonly todos = new Map<string, TextTodo[]|null>();
  private readonly loading = new Set<string>();
  private readonly displayed = new Map<string, HTMLElement>();
  private readonly editings = new Map<string, TextEditing>();
  private generation = 0;
  private requestedTodo:string|null = null;
  private abortController:AbortController;
  private observer:MutationObserver;
  private createButton:HTMLButtonElement;
  private panel:HTMLElement;
  private preview:HTMLElement;
  private draft:Draft|null = null;
  private openTodo:number|null = null;
  private stopPositioning:(() => void)|null = null;

  private readonly scheduleMarking = debounce(() => this.markTexts(), 100);
  private readonly schedulePreview = debounce((id:number, marker:HTMLElement) => this.showPreview(id, marker), 150);
  private readonly scheduleOffer = debounce(() => this.offerCreating(), 200);

  connect():void {
    this.createButton = this.buildCreateButton();
    this.panel = this.buildPanel();
    this.preview = this.buildPreview();
    this.element.append(this.createButton, this.panel, this.preview);

    this.abortController = new AbortController();
    const { signal } = this.abortController;
    document.addEventListener('selectionchange', this.scheduleOffer, { signal });
    document.addEventListener('scroll', () => {
      this.createButton.hidden = true;
      this.hidePreview();
    }, { signal, capture: true, passive: true });
    document.addEventListener(CHANGED_EVENT, () => this.reload(), { signal });
    document.addEventListener('turbo:frame-load', this.scheduleMarking, { signal });
    document.addEventListener('click', (event) => this.confirmCancelling(event), { signal, capture: true });

    this.observer = new MutationObserver(this.scheduleMarking);
    this.observe();
    this.markTexts();
  }

  disconnect():void {
    this.abortController.abort();
    this.observer.disconnect();
    this.scheduleMarking.cancel();
    this.scheduleOffer.cancel();
    this.schedulePreview.cancel();
    this.stopPositioning?.();
    this.draft?.pin.remove();
    this.draft = null;
    CSS.highlights?.delete(HIGHLIGHT);
    document.querySelectorAll('.planner-text-todo-marker').forEach((marker) => marker.remove());
    this.createButton.remove();
    this.panel.remove();
    this.preview.remove();
  }

  closePanel():void {
    this.panel.hidePopover();
  }

  closeOnSuccess(event:CustomEvent<{ success:boolean }>):void {
    if (event.detail.success) { this.closePanel(); }
  }

  saveOnEnter(event:KeyboardEvent):void {
    if (event.isComposing) { return; }

    event.preventDefault();
    this.composerTarget.requestSubmit();
  }

  async save(event:SubmitEvent):Promise<void> {
    event.preventDefault();
    if (!this.draft || this.composerTarget.ariaBusy === 'true') { return; }

    const { text, editing } = this.draft;
    const anchor = editing?.anchorOf(DRAFT) ?? this.draft.anchor;
    const todo = new FormData(this.composerTarget);

    if (editing && !editing.before?.contains(anchor.quote)) {
      editing.keepUntilSaved(todo, this.buildDraftPin(I18n.t('js.planner.unsaved_todo')));
      this.closeComposer();
      return;
    }

    this.composerTarget.ariaBusy = 'true';
    if (await this.createTodo(todo, text, anchor)) { this.closeComposer(); }
    this.composerTarget.ariaBusy = null;
  }

  /** What was typed is kept for the next time, as a click elsewhere closes the composer. */
  discardDraft(event:ToggleEvent):void {
    if (event.newState !== 'closed' || !this.draft) { return; }

    this.stopPositioning?.();
    this.stopPositioning = null;
    this.draft.editing?.remove(DRAFT);
    this.draft.pin.remove();
    this.draft = null;
    this.markTexts();
  }

  private closeComposer():void {
    this.composerTarget.reset();
    this.composerTarget.hidePopover();
  }

  private createTodo(todo:FormData, text:AnnotatedText, anchor:TextAnchor):Promise<boolean> {
    todo.append('task[work_package_id]', text.workPackageId);
    todo.append('from_work_package', text.workPackageId);
    this.appendAnchor(todo, { ...anchor, place: text.place, journal_id: text.journalId ?? '' });

    return this.submit('post', this.composerTarget.action, todo);
  }

  private appendAnchor(body:FormData, anchor:object):void {
    Object.entries(anchor).forEach(([name, value]) => body.append(`task[text_anchor][${name}]`, String(value)));
  }

  private async submit(method:'post'|'patch', url:string, body:FormData):Promise<boolean> {
    try {
      const request = new FetchRequest(method, url, { body, responseKind: 'turbo-stream' });
      const response = await withProgressBar(performTurboStreamRequest(request));

      return response.ok;
    } catch (error) {
      debugLog('Failed to save the to-do', error);
      showErrorToast();
      return false;
    }
  }

  private observe():void {
    this.observer.observe(document.body, { childList: true, subtree: true });
  }

  private reload():void {
    this.todos.clear();
    this.loading.clear();
    this.generation += 1;
    this.markTexts();
  }

  private texts():AnnotatedText[] {
    const texts = Array.from(document.querySelectorAll<HTMLElement>('[data-work-package-id]')).flatMap((root) => {
      const workPackageId = root.dataset.workPackageId!;
      if (!/^\d+$/.test(workPackageId)) { return []; }

      const descriptions = Array.from(root.querySelectorAll<HTMLElement>(DESCRIPTION)).flatMap((description) => (
        this.textWithin(description, DESCRIPTION_TEXT)
          .map((text) => ({ ...text, workPackageId, place: 'description' as const, journalId: null }))
      ));
      const comments = Array.from(root.querySelectorAll<HTMLElement>(COMMENT)).flatMap((comment) => (
        this.textWithin(comment, COMMENT_TEXT)
          .map((text) => ({ ...text, workPackageId, place: 'comment' as const, journalId: Number(comment.dataset.anchorCommentId) }))
      ));

      return [...descriptions, ...comments];
    });

    return uniqBy(texts, 'element');
  }

  private textWithin(container:HTMLElement, displayedText:string):Pick<AnnotatedText, 'element'|'editor'>[] {
    const edited = container.querySelector<HTMLElement>(EDITED_TEXT);
    if (edited) { return edited.ckeditorInstance ? [{ element: edited, editor: edited.ckeditorInstance }] : []; }

    const element = container.querySelector<HTMLElement>(displayedText);
    return element ? [{ element }] : [];
  }

  private markTexts():void {
    this.requestedTodo ??= new URLSearchParams(window.location.search).get(REQUESTED_TODO);
    const texts = this.texts();
    new Set(texts.map(({ workPackageId }) => workPackageId)).forEach((id) => { void this.load(id); });

    // The markers would otherwise be reported as changes to the texts.
    this.observer.disconnect();
    const ranges = texts.flatMap((text) => (text.editor ? this.markEditedText(text, text.editor) : this.markText(text)));
    this.observe();
    if (this.draft && !this.draft.editing) { ranges.push(this.draft.range); }

    if (ranges.length > 0) {
      CSS.highlights?.set(HIGHLIGHT, new Highlight(...ranges));
    } else {
      CSS.highlights?.delete(HIGHLIGHT);
    }
  }

  private markText(text:AnnotatedText):Range[] {
    if (!this.isLoaded(text)) { return []; }

    this.finishEditing(text);
    const todos = this.shownTodos(text);
    this.removeOutdatedMarkers(text.element, todos);
    if (todos.length === 0) { return []; }

    todos.forEach((todo) => this.placeMarker(text.element, todo));

    const index = new TextIndex(text.element);
    return todos.flatMap((todo) => index.find(todo) ?? []);
  }

  private markEditedText(text:AnnotatedText, editor:ICKEditorInstance):Range[] {
    if (!this.isLoaded(text)) { return []; }

    const editing = this.editingOf(text, editor);
    const todos = this.shownTodos(text);
    const ids = [...todos.map(({ id }) => String(id)), ...editing.unsaved.keys(), DRAFT];
    editing.ids.filter((id) => !ids.includes(id)).forEach((id) => editing.remove(id));

    const ranges = todos.map((todo) => {
      const id = String(todo.id);
      const range = editing.mark(id, todo, () => this.buildMarker(todo));
      this.updateMarker(editing.pinOf(id)!, todo);
      return range;
    });
    const newRanges = [...editing.unsaved.keys(), DRAFT].map((id) => {
      const anchor = editing.anchorOf(id);
      return anchor ? editing.mark(id, anchor, () => this.buildDraftPin()) : null;
    });

    return [...ranges, ...newRanges].filter((range) => range !== null);
  }

  private editingOf(text:AnnotatedText, editor:ICKEditorInstance):TextEditing {
    const key = keyOf(text);
    let editing = this.editings.get(key);

    if (editing?.editor !== editor) {
      editing = new TextEditing(editor, text.element, this.displayed.get(key), this.contextLengthValue, this.scheduleMarking);
      this.editings.set(key, editing);
    }

    return editing;
  }

  /** The text is displayed again. Only once it differs from before have the edits been saved. */
  private finishEditing(text:AnnotatedText):void {
    const key = keyOf(text);
    const editing = this.editings.get(key);
    this.displayed.set(key, text.element);
    if (!editing) { return; }

    const index = new TextIndex(text.element);
    if (!editing.cancelled && editing.before?.equals(index)) { return; }

    this.editings.delete(key);
    if (!editing.cancelled) { this.followEdits(text, editing, index); }
  }

  private followEdits(text:AnnotatedText, editing:TextEditing, index:TextIndex):void {
    const savedAnchor = (id:string) => {
      const edited = editing.anchorOf(id);
      const range = edited && index.contains(edited.quote) ? index.find(edited) : null;
      const anchor = range && index.anchorFor(range, this.contextLengthValue);

      return anchor && { range, anchor };
    };

    this.shownTodos(text).forEach((todo) => {
      const saved = savedAnchor(String(todo.id));
      if (!saved) { return; }

      const found = index.find(todo);
      if (found && samePassage(found, saved.range) && todo.quote === saved.anchor.quote) { return; }

      Object.assign(todo, saved.anchor);
      const body = new FormData();
      this.appendAnchor(body, saved.anchor);
      void this.submit('patch', todo.url, body);
    });

    editing.unsaved.forEach((todo, id) => {
      const saved = savedAnchor(id);
      if (saved) { void this.createTodo(todo, text, saved.anchor); }
    });
  }

  private confirmCancelling(event:MouseEvent):void {
    const control = (event.target as Element).closest?.(CANCEL_EDITING);
    const container = control?.closest(`${DESCRIPTION}, ${COMMENT}`);
    if (!container) { return; }

    const editing = Array.from(this.editings.values()).find(({ element }) => container.contains(element));
    if (!editing) { return; }

    if (editing.unsaved.size > 0 && !window.confirm(I18n.t('js.planner.discard_unsaved_todos'))) {
      event.preventDefault();
      event.stopImmediatePropagation();
      return;
    }

    editing.cancelled = true;
  }

  private isLoaded({ workPackageId }:AnnotatedText):boolean {
    return this.todos.has(workPackageId);
  }

  /** Done to-dos only show up in the text when they are looked at from somewhere else. */
  private shownTodos(text:AnnotatedText):TextTodo[] {
    return (this.todos.get(text.workPackageId) ?? []).filter(({ id, done, place, journalId }) => (
      place === text.place && journalId === text.journalId
        && (!done || id === this.openTodo || String(id) === this.requestedTodo)
    ));
  }

  private removeOutdatedMarkers(element:HTMLElement, todos:TextTodo[]):void {
    const ids = new Set(todos.map(({ id }) => String(id)));

    element.querySelectorAll<HTMLElement>('.planner-text-todo-marker').forEach((marker) => {
      if (!ids.has(marker.dataset.todoId!)) { marker.remove(); }
    });
  }

  private placeMarker(element:HTMLElement, todo:TextTodo):void {
    let marker = this.markerOf(todo.id, element);

    if (!marker) {
      const range = new TextIndex(element).find(todo);
      if (range) {
        marker = this.buildMarker(todo);
        this.insertBehind(range, marker);
      }
    }

    if (marker) { this.updateMarker(marker, todo); }

    if (this.requestedTodo === String(todo.id)) {
      this.forgetRequestedTodo();
      (marker ?? element).scrollIntoView({ block: 'center' });
      this.openPanel(todo, element);
    }
  }

  private forgetRequestedTodo():void {
    this.requestedTodo = null;

    const url = new URL(window.location.href);
    url.searchParams.delete(REQUESTED_TODO);
    window.history.replaceState(window.history.state, '', url);
  }

  private insertBehind(range:Range, marker:HTMLElement):void {
    const link = range.endContainer.parentElement?.closest('a');
    if (link) {
      link.after(marker);
    } else {
      range.collapse(false);
      range.insertNode(marker);
    }
  }

  private markerOf(id:number, within:ParentNode = document):HTMLElement|null {
    return within.querySelector<HTMLElement>(`.planner-text-todo-marker[data-todo-id="${id}"]`);
  }

  private buildMarker(todo:TextTodo):HTMLButtonElement {
    const marker = document.createElement('button');
    marker.type = 'button';
    marker.className = 'planner-text-todo-marker';
    marker.dataset.todoId = String(todo.id);
    marker.dataset.testSelector = 'planner-text-todo-marker';
    // The editor would otherwise move the cursor.
    marker.addEventListener('mousedown', (event) => {
      event.preventDefault();
      event.stopPropagation();
    });
    marker.addEventListener('click', (event) => {
      // A click on the description starts editing it.
      event.preventDefault();
      event.stopPropagation();
      this.openPanel(todo, marker);
    });
    ['mouseenter', 'focus'].forEach((name) => marker.addEventListener(name, () => this.schedulePreview(todo.id, marker)));
    ['mouseleave', 'blur'].forEach((name) => marker.addEventListener(name, () => this.hidePreview()));
    ['dblclick', 'keydown'].forEach((name) => marker.addEventListener(name, (event) => event.stopPropagation()));

    return marker;
  }

  private updateMarker(marker:HTMLElement, { id, done, subject, avatar }:TextTodo):void {
    marker.toggleAttribute('data-open', id === this.openTodo);

    const label = I18n.t('js.planner.todo', { subject });
    if (marker.dataset.done === String(done) && marker.ariaLabel === label) { return; }

    marker.dataset.done = String(done);
    marker.ariaLabel = label;
    marker.innerHTML = done ? this.icon(checkIconData) : avatar;
  }

  private async load(workPackageId:string):Promise<void> {
    if (this.todos.has(workPackageId) || this.loading.has(workPackageId)) { return; }

    const { generation } = this;
    this.loading.add(workPackageId);
    const todos = await this.fetchTodos(workPackageId);
    // The to-dos have changed since, and are being loaded again.
    if (generation !== this.generation) { return; }

    this.todos.set(workPackageId, todos);
    this.loading.delete(workPackageId);

    // The open to-do may have been deleted.
    if (this.openTodo !== null && this.loading.size === 0 && !this.findTodo(this.openTodo)) { this.closePanel(); }

    this.markTexts();
    this.scheduleOffer();
  }

  private async fetchTodos(workPackageId:string):Promise<TextTodo[]|null> {
    try {
      const url = `${this.listUrlValue}?work_package_id=${workPackageId}`;
      const response = await fetch(url, { headers: { Accept: 'application/json' } });

      return response.ok ? await response.json() as TextTodo[] : null;
    } catch (error) {
      debugLog('Failed to load to-dos', error);
      return null;
    }
  }

  private selectedText():{ text:AnnotatedText; range:Range }|null {
    const selection = window.getSelection();
    if (!selection || selection.isCollapsed || selection.rangeCount === 0) { return null; }

    const range = selection.getRangeAt(0);
    const text = this.texts().find(({ element }) => element.contains(range.startContainer) && element.contains(range.endContainer));

    return text && this.todos.get(text.workPackageId) ? { text, range } : null;
  }

  private offerCreating():void {
    const selected = this.selectedText();
    this.createButton.hidden = !selected || selected.range.toString().length > this.maxLengthValue;
    if (!selected || this.createButton.hidden) { return; }

    void computePosition(selected.range, this.createButton, {
      strategy: 'fixed',
      placement: 'top',
      middleware: [offset(6), flip(), shift({ padding: 8 })],
    }).then(({ x, y }) => this.moveTo(this.createButton, x, y));
  }

  private create():void {
    const selected = this.selectedText();
    if (!selected) { return; }

    const draft = this.buildDraft(selected.text, selected.range.cloneRange());
    if (!draft) { return; }

    this.draft = draft;
    this.createButton.hidden = true;
    this.markTexts();

    this.composerTarget.querySelector<HTMLElement>('[data-controller~="planner--mentions"]')!.dataset.workPackageId = draft.text.workPackageId;
    this.composerTarget.showPopover();
    this.composerTarget.querySelector('textarea')!.focus();
    this.position(this.composerTarget, draft.pin, 'right-start');
  }

  private buildDraft(text:AnnotatedText, range:Range):Draft|null {
    const anchor = new TextIndex(text.element).anchorFor(range, this.contextLengthValue);
    if (!anchor) { return null; }

    const pin = this.buildDraftPin();
    if (text.editor) {
      const editing = this.editingOf(text, text.editor);
      return editing.markSelection(DRAFT, pin) && { text, anchor, range, pin, editing };
    }

    window.getSelection()?.removeAllRanges();
    this.insertBehind(range.cloneRange(), pin);
    return { text, anchor, range, pin };
  }

  private buildDraftPin(title = ''):HTMLElement {
    const pin = document.createElement('span');
    pin.className = 'planner-text-todo-draft';
    pin.title = title;

    return pin;
  }

  private showPreview(id:number, marker:HTMLElement):void {
    const todo = this.findTodo(id);
    if (!todo || !marker.isConnected || this.openTodo === id) { return; }

    this.preview.innerHTML = todo.preview;
    this.preview.showPopover();

    // The preview grows out of the marker, so it covers it and shares its tip.
    void computePosition(marker, this.preview, {
      strategy: 'fixed',
      placement: 'top-start',
      middleware: [offset(({ rects }) => -rects.reference.height), flip(), shift({ padding: 8 })],
    }).then(({ x, y, placement }) => {
      this.preview.dataset.placement = placement;
      this.moveTo(this.preview, x, y);
    });
  }

  private findTodo(id:number):TextTodo|undefined {
    return Array.from(this.todos.values()).flatMap((todos) => todos ?? []).find((todo) => todo.id === id);
  }

  private hidePreview():void {
    this.schedulePreview.cancel();
    this.preview.hidePopover();
  }

  private showAsOpen(id:number|null):void {
    if (this.openTodo !== null) { this.markerOf(this.openTodo)?.removeAttribute('data-open'); }
    if (id !== null) { this.markerOf(id)?.setAttribute('data-open', ''); }
    this.openTodo = id;
  }

  private openPanel({ id, url }:TextTodo, fallback:Element):void {
    this.hidePreview();
    this.showAsOpen(id);

    const frame = document.createElement('turbo-frame');
    frame.id = FRAME_ID;
    frame.setAttribute('src', url);
    this.panel.replaceChildren(frame);
    this.panel.showPopover();

    // Markers are replaced whenever their text is rendered again.
    let anchor = this.markerOf(id) ?? fallback;
    const reference = {
      getBoundingClientRect: () => {
        anchor = this.markerOf(id) ?? anchor;
        return anchor.getBoundingClientRect();
      },
      contextElement: anchor,
    };

    this.position(this.panel, reference, 'bottom-start');
  }

  private position(element:HTMLElement, reference:ReferenceElement, placement:Placement):void {
    this.stopPositioning?.();
    this.stopPositioning = autoUpdate(reference, element, () => {
      void computePosition(reference, element, {
        strategy: 'fixed',
        placement,
        middleware: [offset(6), flip({ fallbackAxisSideDirection: 'start' }), shift({ padding: 8 })],
      }).then(({ x, y }) => this.moveTo(element, x, y));
    });
  }

  private moveTo(element:HTMLElement, x:number, y:number):void {
    Object.assign(element.style, { left: `${x}px`, top: `${y}px` });
  }

  private buildPanel():HTMLElement {
    const panel = document.createElement('div');
    panel.className = 'planner-text-todo-panel';
    panel.popover = 'auto';
    panel.dataset.testSelector = 'planner-text-todo-panel';
    panel.addEventListener('toggle', (event) => {
      if (event.newState === 'closed') {
        this.stopPositioning?.();
        this.stopPositioning = null;
        this.showAsOpen(null);
        panel.replaceChildren();
        this.scheduleMarking();
      }
    });

    return panel;
  }

  private buildPreview():HTMLElement {
    const preview = document.createElement('div');
    preview.className = 'planner-text-todo-preview';
    preview.popover = 'manual';
    preview.ariaHidden = 'true';
    preview.dataset.testSelector = 'planner-text-todo-preview';

    return preview;
  }

  private buildCreateButton():HTMLButtonElement {
    const button = document.createElement('button');
    button.type = 'button';
    button.hidden = true;
    button.className = 'planner-create-text-todo Button Button--secondary Button--small';
    button.dataset.testSelector = 'planner-create-text-todo';
    button.innerHTML = this.icon(plusIconData);
    button.append(I18n.t('js.planner.create_todo'));
    // Pressing the button would otherwise clear the selection.
    button.addEventListener('mousedown', (event) => event.preventDefault());
    button.addEventListener('click', () => this.create());

    return button;
  }

  private icon(data:Parameters<typeof toDOMString>[0]):string {
    return toDOMString(data, 'small', { 'aria-hidden': 'true', class: 'octicon' });
  }
}
