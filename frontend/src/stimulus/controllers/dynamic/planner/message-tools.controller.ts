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
import { toDOMString, xIconData } from '@openproject/octicons-angular';
import { firstValueFrom } from 'rxjs';
import { debugLog } from 'core-app/shared/helpers/debug_output';
import type { IAttachment } from 'core-app/core/state/attachments/attachment.model';

const UPLOADS = 'planner-message-images';

/** Inserts emojis and images into a plain text field. Images are shown below it, and end the submitted text. */
export default class MessageToolsController extends Controller<HTMLElement> {
  static targets = ['input', 'images', 'file'];

  declare readonly inputTarget:HTMLTextAreaElement;
  declare readonly imagesTarget:HTMLElement;
  declare readonly fileTarget:HTMLInputElement;

  private emojis:HTMLElement|null = null;
  private uploading = 0;
  private abortController:AbortController;

  connect():void {
    this.abortController = new AbortController();
    const { signal } = this.abortController;
    this.inputTarget.addEventListener('keydown', (event) => this.sendOnShortcut(event), { signal });
    this.inputTarget.addEventListener('paste', (event) => this.uploadPasted(event), { signal });
    this.inputTarget.addEventListener('focus', () => this.closeEmojis(), { signal });
    this.inputTarget.form?.addEventListener('submit', (event) => this.holdWhileUploading(event), { signal, capture: true });
    this.inputTarget.form?.addEventListener('formdata', (event) => this.submitImages(event), { signal });
    this.inputTarget.form?.addEventListener('reset', () => this.removeImages(), { signal });
    this.element.addEventListener('keydown', (event) => this.closeOnEscape(event), { signal, capture: true });
  }

  disconnect():void {
    this.abortController.abort();
    this.emojis?.remove();
    this.emojis = null;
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

  chooseImages():void {
    this.fileTarget.click();
  }

  uploadChosen():void {
    const files = Array.from(this.fileTarget.files ?? []);
    this.fileTarget.value = '';
    void this.upload(files);
  }

  private sendOnShortcut(event:KeyboardEvent):void {
    if (event.key !== 'Enter' || !(event.ctrlKey || event.metaKey) || event.isComposing) { return; }

    event.preventDefault();
    this.inputTarget.form?.requestSubmit();
  }

  private uploadPasted(event:ClipboardEvent):void {
    const files = Array.from(event.clipboardData?.files ?? []).filter(({ type }) => type.startsWith('image/'));
    if (files.length === 0) { return; }

    event.preventDefault();
    void this.upload(files);
  }

  private async upload(files:File[]):Promise<void> {
    if (files.length === 0) { return; }

    this.uploading += 1;
    try {
      const { services } = await window.OpenProject.getPluginContext();
      const target = services.configurationService.prepareAttachmentURL ?? services.apiV3Service.attachments.path;
      const uploads = services.attachmentsResourceService.addAttachments(UPLOADS, target, files.map((file) => ({ file })));

      (await firstValueFrom(uploads)).forEach((attachment) => this.addImage(attachment));
      this.inputTarget.focus();
    } catch (error) {
      // The upload has already told the user what went wrong.
      debugLog('Failed to upload images', error);
    } finally {
      this.uploading -= 1;
    }
  }

  private holdWhileUploading(event:SubmitEvent):void {
    if (this.uploading === 0) { return; }

    event.preventDefault();
    event.stopImmediatePropagation();
  }

  private addImage({ fileName, _links }:IAttachment):void {
    const image = document.createElement('img');
    image.src = _links.staticDownloadLocation.href;
    image.alt = fileName;

    const removeButton = document.createElement('button');
    removeButton.type = 'button';
    removeButton.ariaLabel = I18n.t('js.planner.remove_image');
    removeButton.innerHTML = toDOMString(xIconData, 'xsmall', { 'aria-hidden': 'true', class: 'octicon' });

    const item = document.createElement('div');
    item.className = 'planner-message-field--image';
    item.append(image, removeButton);
    removeButton.addEventListener('click', () => {
      item.remove();
      this.requireText();
    });

    this.imagesTarget.append(item);
    this.requireText();
  }

  private get images():HTMLImageElement[] {
    return Array.from(this.imagesTarget.querySelectorAll('img'));
  }

  private requireText():void {
    this.inputTarget.required = this.images.length === 0;
  }

  private removeImages():void {
    this.imagesTarget.replaceChildren();
    this.requireText();
  }

  private submitImages({ formData }:FormDataEvent):void {
    const { name } = this.inputTarget;
    const images = this.images.map((image) => `![${image.alt.replace(/[[\]\\]/g, '')}](${image.getAttribute('src')})`);

    formData.set(name, [formData.get(name) as string, ...images].filter((part) => part.trim()).join('\n\n'));
  }

  private closeOnEscape(event:KeyboardEvent):void {
    if (event.key !== 'Escape' || !this.emojis?.matches(':popover-open')) { return; }

    event.preventDefault();
    event.stopPropagation();
    this.inputTarget.focus();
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
      onEmojiSelect: ({ native }:{ native:string }) => this.insert(native),
    });
    container.append(picker as unknown as HTMLElement);
    this.element.append(container);

    return container;
  }

  private insert(text:string):void {
    const { selectionStart, selectionEnd } = this.inputTarget;

    this.inputTarget.setRangeText(text, selectionStart, selectionEnd, 'end');
    this.inputTarget.focus();
  }
}
