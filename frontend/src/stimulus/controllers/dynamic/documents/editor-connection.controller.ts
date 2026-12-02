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

export default class EditorConnectionController extends Controller {
  static targets = ['error', 'sessionEnded', 'editor'];

  declare readonly errorTarget:HTMLElement;
  declare readonly sessionEndedTarget:HTMLElement;
  declare readonly editorTarget:HTMLElement;

  showBlocked(event:CustomEvent<{ reason?:string }|null>):void {
    if (this.sessionEndedShown) return;

    const sessionEnded = event.detail?.reason === 'session_ended';

    this.errorTarget.hidden = sessionEnded;
    this.sessionEndedTarget.hidden = !sessionEnded;
    this.editorTarget.hidden = true;
  }

  showEditor():void {
    if (this.sessionEndedShown) return;

    this.errorTarget.hidden = true;
    this.editorTarget.hidden = false;
  }

  private get sessionEndedShown():boolean {
    return !this.sessionEndedTarget.hidden;
  }
}
