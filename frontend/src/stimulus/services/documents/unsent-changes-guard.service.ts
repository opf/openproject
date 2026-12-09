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

import type { TurboVisitEvent } from '@hotwired/turbo';

export class UnsentChangesGuard {
  private readonly abortController = new AbortController();
  private leaveConfirmed = false;
  private visitAction:string | null = null;

  constructor(
    private readonly hasUnsentChanges:() => boolean,
    private readonly message:() => string,
  ) {
    const { signal } = this.abortController;

    window.addEventListener('beforeunload', this.onBeforeUnload, { signal });
    document.addEventListener('turbo:before-visit', this.onBeforeVisit, { signal });
    document.addEventListener('turbo:visit', this.onVisit, { signal });
    document.addEventListener('turbo:before-render', this.onBeforeRender, { signal });
    document.addEventListener('turbo:load', this.onLoad, { signal });
  }

  destroy():void {
    this.abortController.abort();
  }

  private readonly onBeforeUnload = (event:BeforeUnloadEvent):void => {
    if (this.leaveConfirmed || window.OpenProject.pageWasSubmitted || !this.hasUnsentChanges()) return;

    event.preventDefault();
    event.returnValue = this.message();
  };

  private readonly onBeforeVisit = (event:Event):void => {
    if (this.confirmLeave()) return;

    event.preventDefault();
  };

  private readonly onVisit = (event:Event):void => {
    this.visitAction = (event as TurboVisitEvent).detail.action;
  };

  /**
   * Back and forward navigation skips `turbo:before-visit`: the browser has already moved through
   * the history, so the render is the last point to keep the document.
   */
  private readonly onBeforeRender = (event:Event):void => {
    if (this.visitAction !== 'restore' || this.confirmLeave()) return;

    event.preventDefault();
  };

  private readonly onLoad = ():void => {
    this.leaveConfirmed = false;
    this.visitAction = null;
  };

  private confirmLeave():boolean {
    if (this.leaveConfirmed || !this.hasUnsentChanges()) return true;

    this.leaveConfirmed = window.confirm(this.message());
    return this.leaveConfirmed;
  }
}
