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

export default class CommentAudienceController extends BaseController {
  static outlets = ['work-packages--activities-tab--editor'];
  declare readonly workPackagesActivitiesTabEditorOutlet:EditorController;
  private get editorOutlet() { return this.workPackagesActivitiesTabEditorOutlet; }

  static targets = ['confirmationDialog', 'audienceMenu', 'menuIcon', 'audienceIcon', 'formContainer', 'learnMoreLink', 'details'];
  declare readonly confirmationDialogTargets:HTMLDialogElement[];
  declare readonly audienceMenuTarget:HTMLElement;
  declare readonly menuIconTarget:SVGElement;
  declare readonly audienceIconTargets:SVGElement[];
  declare readonly formContainerTarget:HTMLElement;
  declare readonly learnMoreLinkTargets:HTMLElement[];
  declare readonly detailsTargets:HTMLElement[];
  declare readonly hasAudienceMenuTarget:boolean;
  declare readonly hasMenuIconTarget:boolean;

  static classes = ['hidden'];
  declare readonly hiddenClass:string;

  static values = {
    isInternal: { type: Boolean, default: false },
  };

  declare isInternalValue:boolean;

  connect():void {
    super.connect();
    this.restoreAudience();
  }

  disconnect():void {
    super.disconnect();
    this.rescueAudience();
  }

  onSubmitEnd(_event:CustomEvent):void {
    this.selectAudience(this.audienceItems[0]);
  }

  updateAudience():void {
    const audience = this.selectedAudience;
    if (!audience) return;

    this.applyAudience(audience);
    this.persistAudience(audience);

    if (this.isInternal(audience)) {
      void this.sanitizeInternalMentions();
    }
  }

  selectInternalAudience():void {
    this.selectAudience(this.audienceItems.find((audience) => this.isInternal(audience)));
  }

  async isInternalValueChanged(currentValue:boolean, previousValue:boolean):Promise<void> {
    if (currentValue === previousValue) return;

    if (this.ckEditorInstance) {
      const editorData = this.ckEditorInstance.getData({ trim: 'none' });
      if (editorData.length === 0) return;

      if (!currentValue && previousValue) {
        const confirmed = await this.askForConfirmation(this.selectedAudience);

        if (confirmed) {
          this.editorOutlet.focusEditor();
        } else {
          this.selectInternalAudience();
          this.editorOutlet.focusEditor();
        }
      }
    }
  }

  private get audienceItems():HTMLElement[] {
    if (!this.hasAudienceMenuTarget) return [];

    return Array.from(this.audienceMenuTarget.querySelectorAll<HTMLElement>('[role="menuitemradio"]'));
  }

  private get selectedAudience():HTMLElement|undefined {
    return this.audienceItems.find((audience) => audience.getAttribute('aria-checked') === 'true');
  }

  private isInternal(audience:HTMLElement):boolean {
    return audience.dataset.internal === 'true';
  }

  private highlight(audience:HTMLElement):void {
    this.audienceItems.forEach((item) => {
      if (item.dataset.highlightClass) this.formContainerTarget.classList.remove(item.dataset.highlightClass);
    });

    if (audience.dataset.highlightClass) this.formContainerTarget.classList.add(audience.dataset.highlightClass);
  }

  private selectAudience(audience:HTMLElement|undefined):void {
    if (audience && audience !== this.selectedAudience) audience.click();
  }

  private showIconOf(audience:HTMLElement):void {
    const icon = this.audienceIconTargets.find((candidate) => audience.contains(candidate));
    if (!icon || !this.hasMenuIconTarget) return;

    const copy = icon.cloneNode(true) as SVGElement;
    copy.setAttribute(`data-${this.identifier}-target`, 'menuIcon');
    this.menuIconTarget.replaceWith(copy);
  }

  private showLearnMoreLinkOf(audience:HTMLElement):void {
    if (this.isMobile()) return; // hidden on mobile

    this.learnMoreLinkTargets.forEach((link) => {
      link.classList.toggle(this.hiddenClass, link.dataset.audience !== audience.dataset.audience);
    });
  }

  private showDetailsOf(audience:HTMLElement):void {
    this.detailsTargets.forEach((details) => {
      details.classList.toggle(this.hiddenClass, details.dataset.audience !== audience.dataset.audience);
    });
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

  private askForConfirmation(audience:HTMLElement|undefined):Promise<boolean> {
    const dialog = this.confirmationDialogTargets.find((candidate) => candidate.dataset.audience === audience?.dataset.audience);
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

  private persistAudience(audience:HTMLElement):void {
    window.OpenProject.guardedLocalStorage(this.storageKey, JSON.stringify(this.isInternal(audience)));
  }

  private rescueAudience():void {
    if (!this.selectedAudience) return;

    this.persistAudience(this.selectedAudience);
  }

  private restoreAudience():void {
    if (!this.hasAudienceMenuTarget) return;

    const storedState = window.OpenProject.guardedLocalStorage(this.storageKey);
    if (typeof storedState !== 'string') return;

    if (this.parseStoredAudience(storedState)) this.selectInternalAudience();

    // The state only carries over a single navigation or reload, and a corrupt
    // value must not be parsed again on every reconnect. Selecting an audience
    // stores it again, so this has to come after.
    this.forgetAudience();
  }

  private forgetAudience():void {
    try {
      localStorage.removeItem(this.storageKey);
    } catch {
      // Storage is unavailable; nothing to forget.
    }
  }

  private parseStoredAudience(storedState:string):boolean|undefined {
    try {
      const parsed:unknown = JSON.parse(storedState);
      return typeof parsed === 'boolean' ? parsed : undefined;
    } catch {
      return undefined;
    }
  }

  private applyAudience(audience:HTMLElement):void {
    this.highlight(audience);
    this.showIconOf(audience);
    this.showLearnMoreLinkOf(audience);
    this.showDetailsOf(audience);
    this.isInternalValue = this.isInternal(audience);
  }

  private get ckEditorInstance() {
    return this.editorOutlet.ckEditorInstance;
  }

  private get storageKey():string {
    return `work-package-${this.workPackageId}-comment-audience`;
  }

  private get workPackageId():string {
    return String(this.indexOutlet.workPackageIdValue);
  }
}
