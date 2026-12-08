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

  static targets = ['confirmationDialog', 'modeMenu', 'menuIcon', 'modeIcon', 'formContainer', 'learnMoreLink'];
  declare readonly confirmationDialogTargets:HTMLDialogElement[];
  declare readonly modeMenuTarget:HTMLElement;
  declare readonly menuIconTarget:SVGElement;
  declare readonly modeIconTargets:SVGElement[];
  declare readonly formContainerTarget:HTMLElement;
  declare readonly learnMoreLinkTarget:HTMLAnchorElement;
  declare hasModeMenuTarget:boolean;
  declare hasMenuIconTarget:boolean;
  declare hasLearnMoreLinkTarget:boolean;

  static classes = ['hidden'];
  declare readonly hiddenClass:string;

  static values = {
    isInternal: { type: Boolean, default: false },
  };

  declare isInternalValue:boolean;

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

  private highlight(mode:HTMLElement):void {
    this.modeItems.forEach((item) => {
      if (item.dataset.highlightClass) this.formContainerTarget.classList.remove(item.dataset.highlightClass);
    });

    if (mode.dataset.highlightClass) this.formContainerTarget.classList.add(mode.dataset.highlightClass);
  }

  private selectMode(mode:HTMLElement|undefined):void {
    if (mode && mode !== this.selectedMode) mode.click();
  }

  private showIconOf(mode:HTMLElement):void {
    const icon = this.modeIconTargets.find((candidate) => mode.contains(candidate));
    if (!icon || !this.hasMenuIconTarget) return;

    const copy = icon.cloneNode(true) as SVGElement;
    copy.setAttribute(`data-${this.identifier}-target`, 'menuIcon');
    this.menuIconTarget.replaceWith(copy);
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
    const dialog = this.confirmationDialogTargets.find((candidate) => candidate.dataset.mode === mode?.dataset.mode);
    if (!dialog) return Promise.resolve(true);

    dialog.returnValue = ''; // Reset the return value on every confirmation dialog
    dialog.showModal();

    return new Promise((resolve) => {
      const confirmButton = dialog.querySelector('[data-submit-dialog-id]');
      confirmButton?.addEventListener('click', () => {
        dialog.returnValue = 'confirm';
      }, { once: true });

      dialog.addEventListener('close', () => {
        resolve(dialog.returnValue === 'confirm');
      }, { once: true });
    });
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
    this.highlight(mode);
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
