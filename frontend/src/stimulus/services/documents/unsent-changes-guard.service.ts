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

import { navigator, type TurboSubmitEndEvent, type TurboVisitEvent, type Visit } from '@hotwired/turbo';

export class UnsentChangesGuard {
  private readonly abortController = new AbortController();
  private leaveConfirmed = false;
  private visitConfirmed = false;
  private followingStreamLink = false;
  private followingSubmission = false;
  private restoringTo:number|null = null;
  private historyIndex = UnsentChangesGuard.restorationIndex() ?? 0;

  constructor(
    private readonly hasUnsentChanges:() => boolean,
    private readonly message:() => string,
  ) {
    const { signal } = this.abortController;

    window.addEventListener('beforeunload', this.onBeforeUnload, { signal });
    document.addEventListener('turbo:click', this.onClick, { signal });
    document.addEventListener('turbo:submit-end', this.onSubmitEnd, { signal });
    document.addEventListener('turbo:before-visit', this.onBeforeVisit, { signal });
    document.addEventListener('turbo:visit', this.onVisit, { signal });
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

  private readonly onClick = (event:Event):void => {
    if (!(event.target instanceof Element) || !event.target.hasAttribute('data-turbo-stream')) return;

    this.followingStreamLink = true;
    queueMicrotask(() => { this.followingStreamLink = false; });
  };

  private readonly onSubmitEnd = (event:Event):void => {
    const { success, fetchResponse } = (event as TurboSubmitEndEvent).detail;
    this.followingSubmission = success && !!fetchResponse?.redirected;
  };

  private readonly onBeforeVisit = (event:Event):void => {
    if (event.defaultPrevented || this.followingStreamLink) return;

    if (this.followingSubmission) {
      this.followingSubmission = false;
      this.visitConfirmed = true;
      return;
    }

    if (this.leaveConfirmed || !this.hasUnsentChanges()) return;

    this.visitConfirmed = window.confirm(this.message());
    if (!this.visitConfirmed) event.preventDefault();
  };

  /**
   * Back and forward start a restore visit without `turbo:before-visit`, after the browser has
   * already moved through the history. It renders on the next frame at the earliest, so it can
   * still be cancelled here.
   */
  private readonly onVisit = (event:Event):void => {
    if ((event as TurboVisitEvent).detail.action !== 'restore') {
      this.leaveConfirmed ||= this.visitConfirmed;
      this.visitConfirmed = false;
      return;
    }

    const index = UnsentChangesGuard.restorationIndex();
    const restoring = this.restoringTo;
    this.restoringTo = null;

    if (index !== null && index === restoring) {
      UnsentChangesGuard.cancelVisit();
      return;
    }

    if (index === null || index === this.historyIndex || this.leaveConfirmed || !this.hasUnsentChanges()) return;

    this.leaveConfirmed = window.confirm(this.message());
    if (this.leaveConfirmed) return;

    UnsentChangesGuard.cancelVisit();
    this.restoringTo = this.historyIndex;
    history.go(this.historyIndex - index);
  };

  private readonly onLoad = ():void => {
    this.leaveConfirmed = false;
    this.visitConfirmed = false;
    this.followingSubmission = false;
    this.restoringTo = null;
    this.historyIndex = UnsentChangesGuard.restorationIndex() ?? 0;
  };

  private static restorationIndex():number|null {
    const index = (history.state as { turbo?:{ restorationIndex?:unknown } } | null)?.turbo?.restorationIndex;
    return typeof index === 'number' ? index : null;
  }

  /**
   * A cancelled visit never completes, and Turbo clears the busy and direction markers it set at
   * the start only on completion. `currentVisit` is missing from Turbo's typings.
   */
  private static cancelVisit():void {
    (navigator as typeof navigator & { currentVisit?:Visit }).currentVisit?.cancel();
    document.documentElement.removeAttribute('aria-busy');
    document.documentElement.removeAttribute('data-turbo-visit-direction');
  }
}
