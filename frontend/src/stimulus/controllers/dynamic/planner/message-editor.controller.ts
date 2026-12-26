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
import { SuggestionMenu } from '@blocknote/core/extensions';
import { computePosition, flip, offset, shift } from '@floating-ui/dom';
import { createElement } from 'react';
import { createRoot, Root } from 'react-dom/client';
import { firstValueFrom } from 'rxjs';
import { debugLog } from 'core-app/shared/helpers/debug_output';
import { Person, PlannerMessageEditor } from '../../../../react/planner/PlannerMessageEditor';
import { toExportableBlocks } from '../../../../react/planner/messageMarkdown';
import type { MessageEditor } from '../../../../react/planner/messageSchema';

const UPLOADS = 'planner-message-images';
// Dialogs of the editor are added to the page, with the font of the editor.
const DIALOG = 'body > div[style*="--bn-font-family"]';

/** Writes a message with BlockNote, and submits it as Markdown with the form around it. */
export default class MessageEditorController extends Controller<HTMLElement> {
  static targets = ['mount', 'file'];

  static values = {
    name: String,
    label: String,
    placeholder: String,
    peopleUrl: String,
    openProjectUrl: String,
    stylesheets: Array,
    mentions: Boolean,
    autofocus: Boolean,
  };

  declare readonly mountTarget:HTMLElement;
  declare readonly fileTarget:HTMLInputElement;
  declare readonly nameValue:string;
  declare readonly labelValue:string;
  declare readonly placeholderValue:string;
  declare readonly peopleUrlValue:string;
  declare readonly openProjectUrlValue:string;
  declare readonly stylesheetsValue:string[];
  declare readonly mentionsValue:boolean;
  declare readonly autofocusValue:boolean;

  protected editor:MessageEditor|null = null;
  private root:Root|null = null;
  private menus:HTMLElement|null = null;
  private emojis:HTMLElement|null = null;
  protected uploading = 0;
  private visible = false;
  private abortController:AbortController;
  private observer:IntersectionObserver;
  private readonly dialogs = new MutationObserver(() => this.liftDialogs());

  connect():void {
    this.abortController = new AbortController();
    const { signal } = this.abortController;
    this.form?.addEventListener('submit', (event) => this.holdBack(event), { signal, capture: true });
    this.form?.addEventListener('formdata', ({ formData }) => formData.set(this.nameValue, this.submittedText), { signal });
    this.form?.addEventListener('reset', () => this.clear(), { signal });
    this.element.addEventListener('keydown', (event) => this.sendOnShortcut(event), { signal, capture: true });
    this.element.addEventListener('keydown', (event) => this.closeOnEscape(event), { signal, capture: true });
    this.mountTarget.addEventListener('focusin', () => this.closeEmojis(), { signal });

    // The editor is only loaded once it is needed, as most of these fields stay hidden.
    this.observer = new IntersectionObserver((entries) => this.toggle(entries[entries.length - 1].isIntersecting));
    this.observer.observe(this.element);
  }

  disconnect():void {
    this.abortController.abort();
    this.observer.disconnect();
    this.dialogs.disconnect();
    this.root?.unmount();
    this.root = null;
    this.editor = null;
    this.visible = false;
    this.emojis?.remove();
    this.emojis = null;
  }

  mention():void {
    if (!this.editor) { return; }

    const { from, $from } = this.editor.prosemirrorState.selection;
    if (/\S$/.test($from.parent.textBetween(0, $from.parentOffset, '', ' '))) {
      this.editor.transact((transaction) => transaction.insertText(' ', from));
    }
    this.editor.getExtension(SuggestionMenu)?.openSuggestionMenu('@', { deleteTriggerCharacter: true });
  }

  chooseImages():void {
    this.fileTarget.click();
  }

  async uploadChosen():Promise<void> {
    const files = Array.from(this.fileTarget.files ?? []);
    this.fileTarget.value = '';

    for (const file of files) {
      try {
        this.insertImage(await this.upload(file));
      } catch (error) {
        // The upload has already told the user what went wrong.
        debugLog('Failed to upload image', error);
      }
    }
  }

  async toggleEmojis(event:Event):Promise<void> {
    const button = event.currentTarget as HTMLElement;
    this.emojis ??= await this.buildEmojis();
    this.emojis.togglePopover();
    if (!this.emojis.matches(':popover-open')) { return; }

    const { x, y } = await computePosition(button, this.emojis, {
      strategy: 'fixed',
      placement: 'top-start',
      middleware: [offset(8), flip(), shift({ padding: 8, crossAxis: true })],
    });
    Object.assign(this.emojis.style, { left: `${x}px`, top: `${y}px` });
  }

  private get form():HTMLFormElement|null {
    return this.element.closest('form');
  }

  protected get submittedText():string {
    return this.markdown;
  }

  protected get isSubmittable():boolean {
    return this.uploading === 0 && this.markdown !== '';
  }

  protected get markdown():string {
    if (!this.editor) { return ''; }

    return this.editor.blocksToMarkdownLossy(toExportableBlocks(this.editor.document)).trim();
  }

  private toggle(visible:boolean):void {
    if (visible === this.visible) { return; }

    this.visible = visible;
    this.dialogs.disconnect();
    if (!visible) { return; }

    this.dialogs.observe(document.body, { childList: true });

    if (this.root) {
      // On top of a popover that was opened again.
      this.menus?.hidePopover();
      this.menus?.showPopover();
      this.focusIfWanted();
    } else {
      void this.start();
    }
  }

  /** On top of the popover that the editor is in. */
  private liftDialogs():void {
    document.querySelectorAll<HTMLElement>(DIALOG).forEach((dialog) => {
      if (dialog.popover) { return; }

      const host = this.element.closest('dialog');
      if (host) { this.moveInto(host, dialog); }

      dialog.classList.add('planner-message-editor-dialog');
      dialog.popover = 'manual';
      dialog.showPopover();
      if (host) { dialog.querySelector<HTMLElement>('input, select, button')?.focus(); }
    });
  }

  /** Everything outside of a modal dialog is inert, so what the editor opens has to be inside. */
  private moveInto(host:HTMLDialogElement, dialog:HTMLElement):void {
    host.append(dialog);
    const { signal } = this.abortController;
    window.addEventListener('keydown', (event) => {
      // Or it would close both.
      if (event.key === 'Escape' && dialog.isConnected) { event.preventDefault(); }
    }, { signal, capture: true });

    // React removes it from where it was put.
    const { body } = document;
    body.removeChild = <T extends Node>(child:T):T => {
      if (child as Node !== dialog) { return Node.prototype.removeChild.call(body, child) as T; }

      Reflect.deleteProperty(body, 'removeChild');
      dialog.remove();
      return child;
    };
  }

  private async start():Promise<void> {
    const shadowRoot = this.mountTarget.shadowRoot ?? this.mountTarget.attachShadow({ mode: 'open' });
    const container = document.createElement('div');
    this.menus = document.createElement('div');
    this.menus.className = 'planner-message-editor-menus';
    this.menus.popover = 'manual';
    this.root = createRoot(container);

    const stylesheets = this.stylesheetsValue.map((href) => this.buildStylesheet(href));
    shadowRoot.replaceChildren(...stylesheets.map(({ link }) => link), container, this.menus);
    this.menus.showPopover();
    const { root, menus } = this;
    await Promise.all(stylesheets.map(({ loaded }) => loaded));
    if (this.root !== root) { return; }

    root.render(createElement(PlannerMessageEditor, {
      label: this.labelValue,
      placeholder: this.placeholderValue || undefined,
      openProjectUrl: this.openProjectUrlValue,
      projectId: document.querySelector<HTMLElement>('meta[name=current_project]')?.dataset.projectId,
      styleTarget: container,
      menuTarget: menus,
      mentions: this.mentionsValue,
      findPeople: this.findPeople,
      uploadFile: this.upload,
      onReady: this.ready,
      onChange: this.showState,
    }));
  }

  private buildStylesheet(href:string):{ link:HTMLLinkElement, loaded:Promise<unknown> } {
    const link = document.createElement('link');
    link.rel = 'stylesheet';
    link.href = href;
    const loaded = new Promise((resolve) => {
      link.addEventListener('load', resolve);
      link.addEventListener('error', resolve);
    });

    return { link, loaded };
  }

  private readonly ready = (editor:MessageEditor) => {
    this.editor = editor;
    this.load(editor);
    this.showState();
    this.focusIfWanted();
  };

  // eslint-disable-next-line @typescript-eslint/no-unused-vars
  protected load(editor:MessageEditor):void {
    // Messages start empty.
  }

  private readonly showState = () => {
    this.element.toggleAttribute('data-empty', !this.editor || this.editor.isEmpty);
  };

  private focusIfWanted():void {
    if (this.autofocusValue) { this.editor?.focus(); }
  }

  private clear():void {
    this.editor?.replaceBlocks(this.editor.document, [{ type: 'paragraph' }]);
    this.showState();
  }

  private holdBack(event:SubmitEvent):void {
    if (this.isSubmittable) { return; }

    event.preventDefault();
    event.stopImmediatePropagation();
    this.editor?.focus();
  }

  private sendOnShortcut(event:KeyboardEvent):void {
    if (event.key !== 'Enter' || !(event.ctrlKey || event.metaKey) || event.isComposing) { return; }

    event.preventDefault();
    event.stopPropagation();
    this.form?.requestSubmit();
  }

  private readonly findPeople = async (query:string):Promise<Person[]> => {
    const url = new URL(this.peopleUrlValue, window.location.origin);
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
  };

  private readonly upload = async (file:File):Promise<{ url:string, name:string }> => {
    this.uploading += 1;
    try {
      const { services } = await window.OpenProject.getPluginContext();
      const target = services.configurationService.prepareAttachmentURL ?? services.apiV3Service.attachments.path;
      const [attachment] = await firstValueFrom(
        services.attachmentsResourceService.addAttachments(UPLOADS, target, [{ file }]),
      );

      return { url: attachment._links.staticDownloadLocation.href, name: attachment.fileName.replace(/[[\]\\]/g, '') };
    } finally {
      this.uploading -= 1;
    }
  };

  private insertImage(props:{ url:string, name:string }):void {
    if (!this.editor) { return; }

    const { block } = this.editor.getTextCursorPosition();
    const [, next] = this.editor.insertBlocks([{ type: 'image', props }, { type: 'paragraph' }], block, 'after');
    if (Array.isArray(block.content) && block.content.length === 0) { this.editor.removeBlocks([block]); }
    this.editor.setTextCursorPosition(next);
    this.editor.focus();
  }

  private closeOnEscape(event:KeyboardEvent):void {
    if (event.key !== 'Escape' || this.editor?.getExtension(SuggestionMenu)?.shown()) { return; }

    event.preventDefault();
    event.stopPropagation();
    if (this.emojis?.matches(':popover-open')) {
      this.closeEmojis();
      this.editor?.focus();
    } else {
      // The editor would keep the key to itself, although it has nothing to close.
      this.passOnEscape();
    }
  }

  protected passOnEscape():void {
    this.element.parentElement!.dispatchEvent(new KeyboardEvent('keydown', { key: 'Escape', bubbles: true }));
  }

  private closeEmojis():void {
    this.emojis?.hidePopover();
  }

  private async buildEmojis():Promise<HTMLElement> {
    const [{ Picker }, { default: data }] = await Promise.all([import('emoji-mart'), import('@emoji-mart/data')]);
    const container = document.createElement('div');
    container.className = 'planner-message-field--emojis';
    container.popover = 'manual';
    container.dataset.testSelector = 'planner-emojis';

    const picker = new Picker({
      data,
      set: 'native',
      theme: document.body.dataset.colorMode ?? 'auto',
      previewPosition: 'none',
      skinTonePosition: 'search',
      autoFocus: true,
      onEmojiSelect: ({ native }:{ native:string }) => {
        this.editor?.insertInlineContent(native, { updateSelection: true });
        this.closeEmojis();
        this.editor?.focus();
      },
    });
    container.append(picker as unknown as HTMLElement);
    this.element.append(container);

    return container;
  }
}
