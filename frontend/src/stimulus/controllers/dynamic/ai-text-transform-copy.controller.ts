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

export const COPIED_DURATION = 2000;

export default class AiTextTransformCopyController extends Controller {
  static targets = ['label', 'copiedLabel'];

  declare readonly labelTarget:HTMLElement;
  declare readonly copiedLabelTarget:HTMLElement;

  private resetTimer:ReturnType<typeof setTimeout>|null = null;

  disconnect():void {
    this.clearResetTimer();
  }

  copied():void {
    this.clearResetTimer();
    this.showCopied(true);
    this.resetTimer = setTimeout(() => {
      this.resetTimer = null;
      this.showCopied(false);
    }, COPIED_DURATION);
  }

  private showCopied(copied:boolean):void {
    this.labelTarget.classList.toggle('v-hidden', copied);
    this.copiedLabelTarget.classList.toggle('v-hidden', !copied);
  }

  private clearResetTimer():void {
    if (this.resetTimer) {
      clearTimeout(this.resetTimer);
      this.resetTimer = null;
    }
  }
}
