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

import { renderStreamMessage } from '@hotwired/turbo';
import type EditorController from './editor.controller';
import BaseController from './base.controller';

export default class InternalCommentController extends BaseController {
  static outlets = ['work-packages--activities-tab--editor'];
  declare readonly workPackagesActivitiesTabEditorOutlet:EditorController;
  private get editorOutlet() { return this.workPackagesActivitiesTabEditorOutlet; }

  static targets = ['confirmationDialog', 'confirmationDescription', 'modeMenu', 'formContainer', 'learnMoreLink'];
  declare readonly confirmationDialogTarget:HTMLDialogElement;
  declare readonly confirmationDescriptionTarget:HTMLElement;
  declare readonly modeMenuTarget:HTMLElement;
  declare readonly formContainerTarget:HTMLElement;
  declare readonly learnMoreLinkTarget:HTMLAnchorElement;
  declare hasModeMenuTarget:boolean;
  declare hasConfirmationDescriptionTarget:boolean;
  declare hasLearnMoreLinkTarget:boolean;

  static classes = ['highlight', 'hidden'];
  declare readonly highlightClass:string;
  declare readonly hiddenClass:string;

  static values = {
    isInternal: { type: Boolean, default: false },
  };

  declare isInternalValue:boolean;

  private defaultConfirmationDescription:string|null = null;

  connect():void {
    super.connect();
    this.restoreInternalState();
  }

  disconnect():void {
    super.disconnect();
    this.rescueInternalState();
  }

  onSubmitEnd(_event:CustomEvent):void {
    this.selectMode(this.modeItems[0]);
  }

  updateInternalState():void {
    const mode = this.selectedMode;
    if (!mode) return;

    this.setInternalStateWithoutPersistence(mode);
    this.persistInternalState(mode);

    if (this.isInternal(mode)) {
      void this.sanitizeInternalMentions();
    }
  }

  selectInternalMode():void {
    this.selectMode(this.modeItems.find((mode) => this.isInternal(mode)));
  }

  async isInternalValueChanged(currentValue:boolean, previousValue:boolean):Promise<void> {
    if (currentValue === previousValue) return;

    if (this.ckEditorInstance) {
      const editorData = this.ckEditorInstance.getData({ trim: 'none' });
      if (editorData.length === 0) return;

      if (!currentValue && previousValue) {
        const confirmed = await this.askForConfirmation(this.selectedMode);

        if (confirmed) {
          this.editorOutlet.focusEditor();
        } else {
          this.selectInternalMode();
          this.editorOutlet.focusEditor();
        }
      }
    }
  }

  private get modeItems():HTMLElement[] {
    if (!this.hasModeMenuTarget) return [];

    return Array.from(this.modeMenuTarget.querySelectorAll<HTMLElement>('[role="menuitemradio"]'));
  }

  private get selectedMode():HTMLElement|undefined {
    return this.modeItems.find((mode) => mode.getAttribute('aria-checked') === 'true');
  }

  private isInternal(mode:HTMLElement):boolean {
    return mode.dataset.internal === 'true';
  }

  private highlightClassOf(mode:HTMLElement):string|undefined {
    return this.isInternal(mode) ? this.highlightClass : mode.dataset.highlightClass;
  }

  private selectMode(mode:HTMLElement|undefined):void {
    if (mode && mode !== this.selectedMode) mode.click();
  }

  private showIconOf(mode:HTMLElement):void {
    const icon = mode.querySelector('.ActionListItem-visual--leading svg');
    const buttonVisual = this.modeMenuTarget.querySelector('.Button-leadingVisual');

    if (icon && buttonVisual) buttonVisual.replaceChildren(icon.cloneNode(true));
  }

  private toggleLearnMoreLink(isChecked:boolean):void {
    if (!this.hasLearnMoreLinkTarget) return;
    if (this.isMobile()) return; // hidden on mobile

    this.learnMoreLinkTarget.classList.toggle(this.hiddenClass, !isChecked);
  }

  private async sanitizeInternalMentions():Promise<void> {
    if (this.ckEditorInstance) {
      const editorData = this.ckEditorInstance.getData({ trim: 'none' });
      if (editorData.length === 0) return;

      const sanitizePath = `/work_packages/${this.workPackageId}/activities/sanitize_internal_mentions`;

      try {
        const response = await fetch(sanitizePath, {
          method: 'POST',
          body: JSON.stringify({ journal: { notes: editorData } }),
          headers: {
            'X-CSRF-Token': this.csrfToken,
            'Content-Type': 'application/json',
          },
        });

        const sanitizedNotesResponse = await response.text();

        if (response.ok) {
          this.ckEditorInstance.setData(sanitizedNotesResponse);
        } else {
          renderStreamMessage(sanitizedNotesResponse);
          throw new Error(`Failed to sanitize internal mentions. Response status: ${response.status}`);
        }
      } catch (error) {
        console.error(error);
      }
    }
  }

  private askForConfirmation(mode:HTMLElement|undefined):Promise<boolean> {
    this.showConfirmationDescriptionOf(mode);
    this.confirmationDialogTarget.returnValue = ''; // Reset the return value on every confirmation dialog
    this.confirmationDialogTarget.showModal();

    return new Promise((resolve) => {
      const confirmButton = this.confirmationDialogTarget.querySelector('[data-submit-dialog-id]');
      confirmButton?.addEventListener('click', () => {
        this.confirmationDialogTarget.returnValue = 'confirm';
      }, { once: true });

      this.confirmationDialogTarget.addEventListener('close', () => {
        resolve(this.confirmationDialogTarget.returnValue === 'confirm');
      }, { once: true });
    });
  }

  private showConfirmationDescriptionOf(mode:HTMLElement|undefined):void {
    if (!this.hasConfirmationDescriptionTarget) return;

    this.defaultConfirmationDescription ??= this.confirmationDescriptionTarget.textContent;
    this.confirmationDescriptionTarget.textContent = mode?.dataset.confirmationDescription ?? this.defaultConfirmationDescription;
  }

  private persistInternalState(mode:HTMLElement):void {
    window.OpenProject.guardedLocalStorage(this.storageKey, JSON.stringify(this.isInternal(mode)));
  }

  private rescueInternalState():void {
    if (!this.selectedMode) return;

    this.persistInternalState(this.selectedMode);
  }

  private restoreInternalState():void {
    if (!this.hasModeMenuTarget) return;

    const storedState = window.OpenProject.guardedLocalStorage(this.storageKey);
    if (typeof storedState !== 'string') return;

    if (this.parseInternalState(storedState)) this.selectInternalMode();

    // The state only carries over a single navigation or reload, and a corrupt
    // value must not be parsed again on every reconnect. Selecting a mode
    // stores it again, so this has to come after.
    this.forgetInternalState();
  }

  private forgetInternalState():void {
    try {
      localStorage.removeItem(this.storageKey);
    } catch {
      // Storage is unavailable; nothing to forget.
    }
  }

  private parseInternalState(storedState:string):boolean|undefined {
    try {
      const parsed:unknown = JSON.parse(storedState);
      return typeof parsed === 'boolean' ? parsed : undefined;
    } catch {
      return undefined;
    }
  }

  private setInternalStateWithoutPersistence(mode:HTMLElement):void {
    this.modeItems.forEach((other) => {
      const highlightClass = this.highlightClassOf(other);
      if (highlightClass) this.formContainerTarget.classList.toggle(highlightClass, other === mode);
    });
    this.showIconOf(mode);
    this.toggleLearnMoreLink(this.isInternal(mode));
    this.isInternalValue = this.isInternal(mode);
  }

  private get ckEditorInstance() {
    return this.editorOutlet.ckEditorInstance;
  }

  private get storageKey():string {
    return `work-package-${this.workPackageId}-internal-comment-state`;
  }

  private get workPackageId():string {
    return String(this.indexOutlet.workPackageIdValue);
  }
}
