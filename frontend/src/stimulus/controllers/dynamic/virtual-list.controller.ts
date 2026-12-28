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

import { Controller, type ActionEvent } from '@hotwired/stimulus';
import type { FrameElement, TurboFrameMissingEvent } from '@hotwired/turbo';
import type { TurboVirtualListElement } from 'turbo-virtual';
import 'turbo-virtual';

export default class VirtualListController extends Controller<HTMLElement> {
  static targets = ['list', 'error'];

  declare readonly listTarget:TurboVirtualListElement;
  declare readonly errorTarget:HTMLElement;

  jump({ params }:ActionEvent):void {
    const { keys } = this.listTarget;
    const key = keys[Math.round(Number(params.position) * (keys.length - 1))];
    if (key) void this.listTarget.reveal(key);
  }

  async refresh():Promise<void> {
    // A reload that is already under way may bring the new order.
    await this.frame?.loaded;
    if (this.element.isConnected && this.listTarget.stale) await this.reload();
  }

  showError():void {
    this.errorTarget.hidden = false;
  }

  retry():void {
    this.errorTarget.hidden = true;
    if (this.listTarget.stale) {
      void this.reload();
    } else {
      this.listTarget.retry();
    }
  }

  private get frame():FrameElement|null {
    return this.element.closest<FrameElement>('turbo-frame[src]');
  }

  private async reload():Promise<void> {
    const { frame } = this;
    if (!frame) return;

    // Turbo would replace the list with "Content missing" when the server answers with an error page.
    const keepList = (event:TurboFrameMissingEvent) => {
      if (event.target !== frame || event.detail.response.ok) return;

      event.preventDefault();
      this.showError();
    };

    frame.addEventListener('turbo:frame-missing', keepList);
    try {
      await frame.reload();
    } finally {
      frame.removeEventListener('turbo:frame-missing', keepList);
    }

    // The promise also resolves when the request failed; only a response sets the attribute.
    if (this.element.isConnected && !frame.hasAttribute('complete')) this.showError();
  }
}
