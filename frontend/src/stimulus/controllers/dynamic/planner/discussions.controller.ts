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
import { checkIconData, commentIconData, lockIconData, toDOMString } from '@openproject/octicons-angular';
import { FetchRequest } from '@rails/request.js';
import { debounce, uniqBy } from 'lodash-es';
import { debugLog } from 'core-app/shared/helpers/debug_output';
import { performTurboStreamRequest, withProgressBar } from 'core-stimulus/helpers/request-helpers';
import { showErrorToast } from 'core-stimulus/helpers/toast-helpers';
import type { ICKEditorInstance } from 'core-app/shared/components/editor/components/ckeditor/ckeditor.types';
import { TextAnchor, TextIndex } from './text-anchor';
import { DRAFT, TextEditing, Unsaved } from './text-editing';

type Kind = 'thread'|'todo';

/** A thread or a to-do about a passage. */
interface Discussion extends TextAnchor {
  id:string;
  kind:Kind;
  title:string;
  restricted:boolean;
  resolved:boolean;
  url:string;
  avatar:string;
  preview:string;
  place:'description'|'comment'|'message';
  journalId:number|null;
  messageId:number|null;
}

interface WorkPackageDiscussions {
  commentable:boolean;
  discussions:Discussion[];
}

interface AnnotatedText {
  element:HTMLElement;
  workPackageId:string;
  place:Discussion['place'];
  journalId:number|null;
  messageId:number|null;
  editor?:ICKEditorInstance;
}

interface Draft {
  kind:Kind;
  composer:HTMLFormElement;
  text:AnnotatedText;
  anchor:TextAnchor;
  range:Range;
  pin:HTMLElement;
  editing?:TextEditing;
}

const REQUESTED_DISCUSSION = 'planner_discussion';
const REQUESTED_MESSAGE = 'planner_message';
const HIGHLIGHT = 'planner-discussion';
const FRAME_ID = 'planner-discussion';
const CHANGED_EVENT = 'op-dispatched:planner-discussions-changed';
const DESCRIPTION = '.inline-edit--container.description';
const DESCRIPTION_TEXT = '.read-value--html';
const COMMENT = '[data-anchor-comment-id]';
const COMMENT_TEXT = '.work-packages-activities-tab-journals-item-component--journal-notes-body .op-uc-container:not(.ck-content)';
const MESSAGE = '[data-planner-message-id]';
const EDITED_TEXT = '.ck-editor__editable_inline';
const CANCEL_EDITING = '.inplace-edit--control--cancel, a[href*="/cancel_edit"]';

// "add_task" of the Material Symbols, which Octicons has no counterpart for.
const CREATE_TODO_ICON = '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" width="16" height="16" fill="currentColor" class="octicon" aria-hidden="true"><path d="M12,22q-2.07,0-3.9-0.79q-1.82-0.79-3.17-2.14Q3.58,17.73 2.79,15.9T2,12Q2,9.92 2.79,8.1Q3.58,6.27 4.93,4.93Q6.28,3.57 8.1,2.79Q9.93,2 12,2q1.63,0 3.08,0.47T17.75,3.8L16.3,5.27q-0.95-0.6-2.03-0.94T12,4Q8.68,4 6.34,6.34T4,12t2.34,5.66T12,20q0.8,0 1.55-0.15T15,19.43l1.5,1.52q-1.02,0.5-2.15,0.78T12,22Zm7-2V17H16V15h3V12h2v3h3v2H21v3H19Zm-8.4-3.4L6.35,12.35l1.4-1.4L10.6,13.8l10-10.03L22,5.18L10.6,16.6Z"/></svg>';

const keyOf = ({ workPackageId, place, journalId, messageId }:AnnotatedText) => [workPackageId, place, journalId, messageId].join(':');
const samePassage = (a:Range, b:Range) => (
  a.compareBoundaryPoints(Range.START_TO_START, b) === 0 && a.compareBoundaryPoints(Range.END_TO_END, b) === 0
);

/**
 * Marks the passages of descriptions, comments and messages that have discussions or to-dos of the user, and offers to
 * create either from selected text, also while the text is edited. Highlights are painted by the browser and the
 * markers contain no text, so neither ends up in the text itself.
 */
export default class DiscussionsController extends Controller<HTMLElement> {
  static targets = ['composer', 'todoComposer'];

  static values = {
    listUrl: String,
    maxLength: Number,
    contextLength: Number,
  };

  declare readonly composerTarget:HTMLFormElement;
  declare readonly todoComposerTarget:HTMLFormElement;
  declare readonly listUrlValue:string;
  declare readonly maxLengthValue:number;
  declare readonly contextLengthValue:number;

  // Null for work packages that can't have discussions, such as to-dos.
  private readonly loaded = new Map<string, WorkPackageDiscussions|null>();
  private readonly loading = new Set<string>();
  private readonly displayed = new Map<string, HTMLElement>();
  private readonly editings = new Map<string, TextEditing>();
  private readonly markerContents = new WeakMap<HTMLElement, string>();
  private generation = 0;
  private escapeTaken = false;
  private requestedDiscussion:string|null = null;
  private requestedMessage:string|null = null;
  private abortController:AbortController;
  private observer:MutationObserver;
  private actions:HTMLElement;
  private threadAction:HTMLElement;
  private panel:HTMLElement;
  private preview:HTMLElement;
  private draft:Draft|null = null;
  private openDiscussion:string|null = null;
  private readonly positioned = new Map<HTMLElement, () => void>();

  private readonly scheduleMarking = debounce(() => this.markTexts(), 100);
  private readonly schedulePreview = debounce((id:string, marker:HTMLElement) => this.showPreview(id, marker), 150);
  private readonly scheduleOffer = debounce(() => this.offerCreating(), 200);

  connect():void {
    this.actions = this.buildActions();
    this.panel = this.buildPanel();
    this.preview = this.buildPreview();
    this.element.append(this.actions, this.panel, this.preview);

    this.abortController = new AbortController();
    const { signal } = this.abortController;
    document.addEventListener('selectionchange', this.scheduleOffer, { signal });
    document.addEventListener('scroll', () => {
      this.actions.hidePopover();
      this.hidePreview();
    }, { signal, capture: true, passive: true });
    document.addEventListener('pointerdown', (event) => this.closeOnPointerDown(event), { signal, capture: true });
    document.addEventListener('keydown', (event) => this.closeOnEscape(event), { signal, capture: true });
    document.addEventListener('keydown', (event) => this.closeOnEscape(event), { signal });
    document.addEventListener(CHANGED_EVENT, () => this.reload(), { signal });
    document.addEventListener('turbo:frame-load', () => {
      this.scheduleMarking();
      this.showRequestedMessage();
    }, { signal });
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
    this.positioned.forEach((stop) => stop());
    this.draft?.pin.remove();
    this.draft = null;
    CSS.highlights?.delete(HIGHLIGHT);
    document.querySelectorAll('.planner-discussion-marker').forEach((marker) => marker.remove());
    this.actions.remove();
    this.panel.remove();
    this.preview.remove();
  }

  closePanel():void {
    this.panel.hidePopover();
  }

  closeOnSuccess(event:CustomEvent<{ success:boolean }>):void {
    if (event.detail.success) { this.closePanel(); }
  }

  async save(event:SubmitEvent):Promise<void> {
    event.preventDefault();
    if (!this.draft || this.draft.composer.ariaBusy === 'true') { return; }

    const { text, editing, composer, kind } = this.draft;
    const anchor = editing?.anchorOf(DRAFT) ?? this.draft.anchor;
    const created = { body: new FormData(composer), url: composer.action };

    if (editing && !editing.before?.contains(anchor.quote)) {
      editing.keepUntilSaved(created, this.buildDraftPin(I18n.t(kind === 'todo' ? 'js.planner.unsaved_todo' : 'js.planner.unsaved_discussion')));
      this.closeComposer(composer);
      return;
    }

    composer.ariaBusy = 'true';
    if (await this.createDiscussion(created, text, anchor)) { this.closeComposer(composer); }
    composer.ariaBusy = null;
  }

  /** What was typed is kept for the next time, as a click elsewhere closes the composer. */
  discardDraft(event:ToggleEvent):void {
    if (event.newState !== 'closed' || this.draft?.composer !== event.target) { return; }

    this.stopPositioning(this.draft.composer);
    this.draft.editing?.remove(DRAFT);
    this.draft.pin.remove();
    this.draft = null;
    this.markTexts();
  }

  private closeComposer(composer:HTMLFormElement):void {
    composer.reset();
    composer.hidePopover();
  }

  private createDiscussion({ body, url }:Unsaved, text:AnnotatedText, anchor:TextAnchor):Promise<boolean> {
    body.append('work_package_id', text.workPackageId);
    this.appendAnchor(body, { ...anchor, place: text.place, journal_id: text.journalId ?? '', message_id: text.messageId ?? '' });

    return this.submit('post', url, body);
  }

  private appendAnchor(body:FormData, anchor:object):void {
    Object.entries(anchor).forEach(([name, value]) => body.append(`discussion[text_anchor][${name}]`, String(value)));
  }

  private async submit(method:'post'|'patch', url:string, body:FormData):Promise<boolean> {
    try {
      const request = new FetchRequest(method, url, { body, responseKind: 'turbo-stream' });
      const response = await withProgressBar(performTurboStreamRequest(request));

      return response.ok;
    } catch (error) {
      debugLog('Failed to save the discussion', error);
      showErrorToast();
      return false;
    }
  }

  private observe():void {
    this.observer.observe(document.body, { childList: true, subtree: true });
  }

  /** What was loaded before stays marked in the meantime. */
  private reload():void {
    const displayed = new Set(this.texts().map(({ workPackageId }) => workPackageId));
    Array.from(this.loaded.keys()).filter((id) => !displayed.has(id)).forEach((id) => this.loaded.delete(id));
    this.loading.clear();
    this.generation += 1;
    displayed.forEach((id) => { void this.load(id, true); });
  }

  private texts():AnnotatedText[] {
    const texts = Array.from(document.querySelectorAll<HTMLElement>('[data-work-package-id]')).flatMap((root) => {
      const workPackageId = root.dataset.workPackageId!;
      if (!/^\d+$/.test(workPackageId)) { return []; }

      const descriptions = Array.from(root.querySelectorAll<HTMLElement>(DESCRIPTION)).flatMap((description) => (
        this.textWithin(description, DESCRIPTION_TEXT)
          .map((text) => ({ ...text, workPackageId, place: 'description' as const, journalId: null, messageId: null }))
      ));
      const comments = Array.from(root.querySelectorAll<HTMLElement>(COMMENT)).flatMap((comment) => (
        this.textWithin(comment, COMMENT_TEXT)
          .map((text) => ({
            ...text,
            workPackageId,
            place: 'comment' as const,
            journalId: Number(comment.dataset.anchorCommentId),
            messageId: null,
          }))
      ));

      return [...descriptions, ...comments];
    });

    return uniqBy([...texts, ...this.messages()], 'element');
  }

  private messages():AnnotatedText[] {
    return Array.from(this.panel.querySelectorAll<HTMLElement>(MESSAGE)).map((element) => ({
      element,
      workPackageId: element.dataset.plannerMessageWorkPackageId!,
      place: 'message',
      journalId: null,
      messageId: Number(element.dataset.plannerMessageId),
    }));
  }

  private textWithin(container:HTMLElement, displayedText:string):Pick<AnnotatedText, 'element'|'editor'>[] {
    const edited = container.querySelector<HTMLElement>(EDITED_TEXT);
    if (edited) { return edited.ckeditorInstance ? [{ element: edited, editor: edited.ckeditorInstance }] : []; }

    const element = container.querySelector<HTMLElement>(displayedText);
    return element ? [{ element }] : [];
  }

  private markTexts():void {
    const params = new URLSearchParams(window.location.search);
    this.requestedDiscussion ??= params.get(REQUESTED_DISCUSSION);
    this.requestedMessage ??= params.get(REQUESTED_MESSAGE);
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
    const discussions = this.shownDiscussions(text);
    this.removeOutdatedMarkers(text.element, discussions);
    if (discussions.length === 0) { return []; }

    discussions.forEach((discussion) => this.placeMarker(text.element, discussion));

    const index = new TextIndex(text.element);
    return discussions.flatMap((discussion) => index.find(discussion) ?? []);
  }

  private markEditedText(text:AnnotatedText, editor:ICKEditorInstance):Range[] {
    if (!this.isLoaded(text)) { return []; }

    const editing = this.editingOf(text, editor);
    const discussions = this.shownDiscussions(text);
    const ids = [...discussions.map(({ id }) => id), ...editing.unsaved.keys(), DRAFT];
    editing.ids.filter((id) => !ids.includes(id)).forEach((id) => editing.remove(id));

    const ranges = discussions.map((discussion) => {
      const { id } = discussion;
      const range = editing.mark(id, discussion, () => this.buildMarker(discussion));
      this.updateMarker(editing.pinOf(id)!, discussion);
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

    this.shownDiscussions(text).forEach((discussion) => {
      const saved = savedAnchor(discussion.id);
      if (!saved) { return; }

      const found = index.find(discussion);
      if (found && samePassage(found, saved.range) && discussion.quote === saved.anchor.quote) { return; }

      Object.assign(discussion, saved.anchor);
      const body = new FormData();
      this.appendAnchor(body, saved.anchor);
      void this.submit('patch', discussion.url, body);
    });

    editing.unsaved.forEach((unsaved, id) => {
      const saved = savedAnchor(id);
      if (saved) { void this.createDiscussion(unsaved, text, saved.anchor); }
    });
  }

  private confirmCancelling(event:MouseEvent):void {
    const control = (event.target as Element).closest?.(CANCEL_EDITING);
    const container = control?.closest(`${DESCRIPTION}, ${COMMENT}`);
    if (!container) { return; }

    const editing = Array.from(this.editings.values()).find(({ element }) => container.contains(element));
    if (!editing) { return; }

    if (editing.unsaved.size > 0 && !window.confirm(I18n.t('js.planner.discard_unsaved_discussions'))) {
      event.preventDefault();
      event.stopImmediatePropagation();
      return;
    }

    editing.cancelled = true;
  }

  private isLoaded({ workPackageId }:AnnotatedText):boolean {
    return this.loaded.has(workPackageId);
  }

  /** Resolved discussions only show up in the text when they are looked at from somewhere else. */
  private shownDiscussions(text:AnnotatedText):Discussion[] {
    return (this.loaded.get(text.workPackageId)?.discussions ?? []).filter(({ id, resolved, place, journalId, messageId }) => (
      place === text.place && journalId === text.journalId && messageId === text.messageId
        && (!resolved || id === this.openDiscussion || id === this.requestedDiscussion)
    ));
  }

  private removeOutdatedMarkers(element:HTMLElement, discussions:Discussion[]):void {
    const ids = new Set(discussions.map(({ id }) => id));

    element.querySelectorAll<HTMLElement>('.planner-discussion-marker').forEach((marker) => {
      if (!ids.has(marker.dataset.discussionId!)) { marker.remove(); }
    });
  }

  private placeMarker(element:HTMLElement, discussion:Discussion):void {
    let marker = this.markerOf(discussion.id, element);

    if (!marker) {
      const range = new TextIndex(element).find(discussion);
      if (range) {
        marker = this.buildMarker(discussion);
        this.insertBehind(range, marker);
      }
    }

    if (marker) { this.updateMarker(marker, discussion); }

    if (this.requestedDiscussion === discussion.id) {
      this.forgetRequestedDiscussion();
      (marker ?? element).scrollIntoView({ block: 'center' });
      this.openPanel(discussion, element);
    }
  }

  private forgetRequestedDiscussion():void {
    this.requestedDiscussion = null;

    const url = new URL(window.location.href);
    url.searchParams.delete(REQUESTED_DISCUSSION);
    url.searchParams.delete(REQUESTED_MESSAGE);
    window.history.replaceState(window.history.state, '', url);
  }

  private showRequestedMessage():void {
    if (this.requestedMessage === null) { return; }

    const message = this.panel.querySelector(`[data-planner-message-id="${CSS.escape(this.requestedMessage)}"]`);
    if (!message) { return; }

    this.requestedMessage = null;
    message.scrollIntoView({ block: 'nearest' });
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

  private markerOf(id:string, within:ParentNode = document):HTMLElement|null {
    return within.querySelector<HTMLElement>(`.planner-discussion-marker[data-discussion-id="${id}"]`);
  }

  private buildMarker(discussion:Discussion):HTMLButtonElement {
    const marker = document.createElement('button');
    marker.type = 'button';
    marker.className = 'planner-discussion-marker';
    marker.dataset.discussionId = discussion.id;
    marker.dataset.testSelector = 'planner-discussion-marker';
    // The editor would otherwise move the cursor.
    marker.addEventListener('mousedown', (event) => {
      event.preventDefault();
      event.stopPropagation();
    });
    marker.addEventListener('click', (event) => {
      // A click on the description starts editing it.
      event.preventDefault();
      event.stopPropagation();
      this.openPanel(discussion, marker);
    });
    ['mouseenter', 'focus'].forEach((name) => marker.addEventListener(name, () => this.schedulePreview(discussion.id, marker)));
    ['mouseleave', 'blur'].forEach((name) => marker.addEventListener(name, () => this.hidePreview()));
    ['dblclick', 'keydown'].forEach((name) => marker.addEventListener(name, (event) => event.stopPropagation()));

    return marker;
  }

  private updateMarker(marker:HTMLElement, { id, kind, title, restricted, resolved, avatar }:Discussion):void {
    marker.toggleAttribute('data-open', id === this.openDiscussion);

    const thread = restricted ? 'js.planner.private_discussion' : 'js.planner.discussion';
    const label = I18n.t(kind === 'todo' ? 'js.planner.todo' : thread, { title });
    const content = resolved ? this.icon(checkIconData) : avatar;
    if (marker.ariaLabel === label && this.markerContents.get(marker) === content) { return; }

    marker.dataset.resolved = String(resolved);
    marker.ariaLabel = label;
    this.markerContents.set(marker, content);
    marker.innerHTML = content;
    if (restricted) { marker.insertAdjacentHTML('beforeend', `<span class="planner-discussion-lock">${this.icon(lockIconData, 'xsmall')}</span>`); }
  }

  private async load(workPackageId:string, again = false):Promise<void> {
    if ((this.loaded.has(workPackageId) && !again) || this.loading.has(workPackageId)) { return; }

    const { generation } = this;
    this.loading.add(workPackageId);
    const discussions = await this.fetchDiscussions(workPackageId);
    // The discussions have changed since, and are being loaded again.
    if (generation !== this.generation) { return; }

    this.loaded.set(workPackageId, discussions);
    this.loading.delete(workPackageId);

    // The open discussion may have been deleted.
    if (this.openDiscussion !== null && this.loading.size === 0 && !this.findDiscussion(this.openDiscussion)) { this.closePanel(); }

    this.markTexts();
    this.scheduleOffer();
  }

  private async fetchDiscussions(workPackageId:string):Promise<WorkPackageDiscussions|null> {
    try {
      const url = `${this.listUrlValue}?work_package_id=${workPackageId}`;
      const response = await fetch(url, { headers: { Accept: 'application/json' } });

      return response.ok ? await response.json() as WorkPackageDiscussions : null;
    } catch (error) {
      debugLog('Failed to load discussions', error);
      return null;
    }
  }

  private selectedText():{ text:AnnotatedText; range:Range }|null {
    const selection = window.getSelection();
    if (!selection || selection.isCollapsed || selection.rangeCount === 0) { return null; }

    const range = selection.getRangeAt(0);
    const text = this.texts().find(({ element }) => element.contains(range.startContainer) && element.contains(range.endContainer));

    return text && this.loaded.get(text.workPackageId) ? { text, range } : null;
  }

  private offerCreating():void {
    const selected = this.selectedText();
    if (!selected || selected.range.toString().length > this.maxLengthValue) {
      this.actions.hidePopover();
      return;
    }

    this.threadAction.classList.toggle('d-none', selected.text.place === 'message');
    this.show(this.actions);

    void computePosition(selected.range, this.actions, {
      strategy: 'fixed',
      placement: 'top',
      middleware: [offset(6), flip(), shift({ padding: 8 })],
    }).then(({ x, y }) => this.moveTo(this.actions, x, y));
  }

  private create(kind:Kind):void {
    const selected = this.selectedText();
    if (!selected) { return; }

    const draft = this.buildDraft(kind, selected.text, selected.range.cloneRange());
    if (!draft) { return; }

    this.draft = draft;
    this.actions.hidePopover();
    this.markTexts();

    if (kind === 'thread') { this.prepareComposer(draft.text); }
    if (draft.text.place !== 'message') { this.closePanel(); }
    draft.composer.showPopover();
    // The field for messages takes the focus by itself.
    draft.composer.querySelector<HTMLElement>('input[type="text"]')?.focus();
    this.position(draft.composer, draft.pin, 'right-start');
  }

  private prepareComposer({ workPackageId, journalId }:AnnotatedText):void {
    const field = this.composerTarget.querySelector<HTMLElement>('[data-controller~="planner--message-editor"]')!;
    field.dataset.workPackageId = workPackageId;
    field.dataset.journalId = String(journalId ?? '');

    // Those who may not comment can still keep a discussion to themselves.
    const { commentable } = this.loaded.get(workPackageId)!;
    const restricted = this.composerTarget.elements.namedItem('discussion[restricted]') as HTMLInputElement;
    if (!commentable) { restricted.checked = true; }
    restricted.onclick = () => commentable;
  }

  private buildDraft(kind:Kind, text:AnnotatedText, range:Range):Draft|null {
    const anchor = new TextIndex(text.element).anchorFor(range, this.contextLengthValue);
    if (!anchor) { return null; }

    const pin = this.buildDraftPin();
    const composer = kind === 'todo' ? this.todoComposerTarget : this.composerTarget;
    const draft = { kind, composer, text, anchor, range, pin };
    if (text.editor) {
      const editing = this.editingOf(text, text.editor);
      return editing.markSelection(DRAFT, pin) && { ...draft, editing };
    }

    window.getSelection()?.removeAllRanges();
    this.insertBehind(range.cloneRange(), pin);
    return draft;
  }

  private buildDraftPin(title = ''):HTMLElement {
    const pin = document.createElement('span');
    pin.className = 'planner-discussion-draft';
    pin.title = title;

    return pin;
  }

  private showPreview(id:string, marker:HTMLElement):void {
    const discussion = this.findDiscussion(id);
    if (!discussion || !marker.isConnected || this.openDiscussion === id) { return; }

    this.preview.innerHTML = discussion.preview;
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

  private findDiscussion(id:string):Discussion|undefined {
    return Array.from(this.loaded.values()).flatMap((loaded) => loaded?.discussions ?? []).find((discussion) => discussion.id === id);
  }

  private hidePreview():void {
    this.schedulePreview.cancel();
    this.preview.hidePopover();
  }

  private showAsOpen(id:string|null):void {
    if (this.openDiscussion !== null) { this.markerOf(this.openDiscussion)?.removeAttribute('data-open'); }
    if (id !== null) { this.markerOf(id)?.setAttribute('data-open', ''); }
    this.openDiscussion = id;
  }

  private openPanel({ id, url }:Discussion, fallback:Element):void {
    const threadMarker = this.panel.contains(fallback) && this.openDiscussion ? this.markerOf(this.openDiscussion) : null;
    this.hidePreview();
    this.showAsOpen(id);

    const frame = document.createElement('turbo-frame');
    frame.id = FRAME_ID;
    frame.setAttribute('src', url);
    this.panel.replaceChildren(frame);
    this.show(this.panel);

    // Markers are replaced whenever their text is rendered again.
    const anchor = threadMarker ?? this.markerOf(id) ?? fallback;
    let rect = anchor.getBoundingClientRect();
    const reference = {
      getBoundingClientRect: () => {
        const current = this.markerOf(id) ?? anchor;
        if (current.isConnected) { rect = current.getBoundingClientRect(); }
        return rect;
      },
      contextElement: anchor,
    };

    this.position(this.panel, reference, 'bottom-start');
  }

  private position(element:HTMLElement, reference:ReferenceElement, placement:Placement):void {
    this.stopPositioning(element);
    this.positioned.set(element, autoUpdate(reference, element, () => {
      void computePosition(reference, element, {
        strategy: 'fixed',
        placement,
        middleware: [offset(6), flip({ fallbackAxisSideDirection: 'start' }), shift({ padding: 8 })],
      }).then(({ x, y }) => this.moveTo(element, x, y));
    }));
  }

  private stopPositioning(element:HTMLElement):void {
    this.positioned.get(element)?.();
    this.positioned.delete(element);
  }

  private show(popover:HTMLElement):void {
    if (!popover.matches(':popover-open')) { popover.showPopover(); }
  }

  private moveTo(element:HTMLElement, x:number, y:number):void {
    Object.assign(element.style, { left: `${x}px`, top: `${y}px` });
  }

  /** The topmost first. */
  private get openPopovers():HTMLElement[] {
    return [this.todoComposerTarget, this.composerTarget, this.panel].filter((popover) => popover.matches(':popover-open'));
  }

  /** What was opened from a popover and closes by itself: a menu, or a dialog of the message editor. */
  private get hasOpenLayer():boolean {
    return document.querySelector('.planner-message-editor-dialog:popover-open') !== null
      || this.panel.querySelector('[popover="auto"]:popover-open') !== null;
  }

  private closeOnPointerDown(event:PointerEvent):void {
    if (this.hasOpenLayer) { return; }

    const path = event.composedPath();
    if (path.includes(this.actions)) { return; }

    // A to-do about a message is written next to it.
    if (this.draft?.text.place === 'message' && path.includes(this.draft.composer)) { return; }

    this.openPopovers.filter((popover) => !path.includes(popover)).forEach((popover) => popover.hidePopover());
  }

  private closeOnEscape(event:KeyboardEvent):void {
    if (event.key !== 'Escape') { return; }

    if (event.eventPhase === Event.CAPTURING_PHASE) {
      this.escapeTaken = this.hasOpenLayer;
    } else if (!this.escapeTaken && !event.defaultPrevented) {
      const marker = this.openDiscussion === null ? null : this.markerOf(this.openDiscussion);
      const [topmost] = this.openPopovers;
      topmost?.hidePopover();
      if (topmost === this.panel) { marker?.focus(); }
    }
  }

  private buildPanel():HTMLElement {
    const panel = document.createElement('div');
    panel.className = 'planner-discussion-panel';
    panel.popover = 'manual';
    panel.dataset.testSelector = 'planner-discussion-panel';
    panel.addEventListener('toggle', (event) => {
      if (event.newState === 'closed') {
        this.stopPositioning(panel);
        this.showAsOpen(null);
        panel.replaceChildren();
        this.scheduleMarking();
      }
    });

    return panel;
  }

  private buildPreview():HTMLElement {
    const preview = document.createElement('div');
    preview.className = 'planner-discussion-preview';
    preview.popover = 'manual';
    preview.ariaHidden = 'true';
    preview.dataset.testSelector = 'planner-discussion-preview';

    return preview;
  }

  private buildActions():HTMLElement {
    const actions = document.createElement('div');
    actions.popover = 'manual';
    actions.className = 'planner-selection-actions';
    this.threadAction = this.buildAction(
      'thread',
      this.icon(commentIconData),
      I18n.t('js.planner.start_discussion'),
      'planner-create-discussion',
    );
    actions.append(
      this.threadAction,
      this.buildAction('todo', CREATE_TODO_ICON, I18n.t('js.planner.create_todo'), 'planner-create-todo'),
    );

    return actions;
  }

  private buildAction(kind:Kind, icon:string, label:string, testSelector:string):HTMLButtonElement {
    const button = document.createElement('button');
    button.type = 'button';
    button.className = 'Button Button--secondary Button--small';
    button.dataset.testSelector = testSelector;
    button.innerHTML = icon;
    button.append(label);
    // Pressing the button would otherwise clear the selection.
    button.addEventListener('mousedown', (event) => event.preventDefault());
    button.addEventListener('click', () => this.create(kind));

    return button;
  }

  private icon(data:Parameters<typeof toDOMString>[0], size:'xsmall'|'small' = 'small'):string {
    return toDOMString(data, size, { 'aria-hidden': 'true', class: 'octicon' });
  }
}
