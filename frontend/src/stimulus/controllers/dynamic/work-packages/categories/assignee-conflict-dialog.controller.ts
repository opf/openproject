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
import type { DialogCloseDetail } from 'core-turbo/dialog-stream-action';

export const CATEGORY_ASSIGNEE_CONFLICT_RESOLVED_EVENT = 'op:category-assignee-conflict:resolved';

export type CategoryAssigneeConflictResolution =
  | { action:'keep' }
  | { action:'assign'; assigneeId:string; assigneeName:string };

declare global {
  interface DocumentEventMap {
    'op:category-assignee-conflict:resolved':CustomEvent<CategoryAssigneeConflictResolution>;
  }
}

export default class AssigneeConflictDialogController extends Controller<HTMLDialogElement> {
  static targets = ['assignRadio', 'assigneeSelect'];

  declare readonly assignRadioTarget:HTMLInputElement;
  declare readonly assigneeSelectTarget:HTMLSelectElement;

  private resolved = false;

  connect():void {
    document.addEventListener('dialog:close', this.dialogClosed);
  }

  disconnect():void {
    document.removeEventListener('dialog:close', this.dialogClosed);
    this.resolve({ action: 'keep' });
  }

  selectAssign():void {
    this.assignRadioTarget.checked = true;
  }

  apply(event:SubmitEvent):void {
    event.preventDefault();

    const selected = this.assigneeSelectTarget.selectedOptions[0];

    if (this.assignRadioTarget.checked && selected?.value) {
      this.resolve({
        action: 'assign',
        assigneeId: selected.value,
        assigneeName: selected.dataset.assigneeName!,
      });
    } else {
      this.resolve({ action: 'keep' });
    }

    this.element.close('close-event-already-dispatched');
  }

  private dialogClosed = (event:CustomEvent<DialogCloseDetail>):void => {
    if (event.detail.dialog === this.element) {
      this.resolve({ action: 'keep' });
    }
  };

  private resolve(detail:CategoryAssigneeConflictResolution):void {
    if (this.resolved) return;

    this.resolved = true;
    document.dispatchEvent(new CustomEvent(CATEGORY_ASSIGNEE_CONFLICT_RESOLVED_EVENT, { detail }));
  }
}
