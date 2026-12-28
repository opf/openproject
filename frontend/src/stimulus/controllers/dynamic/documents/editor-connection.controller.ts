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
import { announce } from '@primer/live-region-element';
import { LIVE_REGION_ANNOUNCEMENT_DELAY } from '../../flash.controller';

export default class EditorConnectionController extends Controller {
  static targets = ['error', 'sessionEnded', 'editor'];

  declare readonly errorTarget:HTMLElement;
  declare readonly sessionEndedTarget:HTMLElement;
  declare readonly editorTarget:HTMLElement;

  private announcedNotice:HTMLElement|null = null;

  showBlocked(event:CustomEvent<{ reason?:string }|null>):void {
    if (this.sessionEndedShown) return;

    const sessionEnded = event.detail?.reason === 'session_ended';

    const notice = sessionEnded ? this.sessionEndedTarget : this.errorTarget;
    const editorHadFocus = this.editorTarget.contains(document.activeElement);

    this.errorTarget.hidden = sessionEnded;
    this.sessionEndedTarget.hidden = !sessionEnded;
    this.editorTarget.hidden = true;

    if (editorHadFocus) notice.querySelector('a')?.focus();
    this.announceOnce(notice);
  }

  showEditor():void {
    if (this.sessionEndedShown) return;

    this.errorTarget.hidden = true;
    this.editorTarget.hidden = false;
    this.announcedNotice = null;
  }

  private announceOnce(notice:HTMLElement):void {
    if (this.announcedNotice === notice) return;

    this.announcedNotice = notice;
    const message = notice.textContent.replace(/\s+/g, ' ').trim();

    // Assertive announcements cannot use the library's delay option, so the pause is applied here.
    window.setTimeout(() => {
      if (notice.isConnected && !notice.hidden) void announce(message, { politeness: 'assertive', from: notice });
    }, LIVE_REGION_ANNOUNCEMENT_DELAY);
  }

  private get sessionEndedShown():boolean {
    return !this.sessionEndedTarget.hidden;
  }
}
