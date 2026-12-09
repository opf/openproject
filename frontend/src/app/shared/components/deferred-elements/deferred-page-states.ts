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

import { Component, inject } from '@angular/core';
import { I18nService } from 'core-app/core/i18n/i18n.service';

@Component({
  selector: 'op-deferred-page-loading',
  template: `
    <div class="op-loading-indicator" role="status" [attr.aria-label]="label">
      <div></div><div></div>
    </div>
  `,
})
export class DeferredPageLoadingComponent {
  readonly label = inject(I18nService).t('js.ajax.loading');
}

@Component({
  selector: 'op-deferred-page-error',
  template: `
    <div class="op-toast -error" role="alert">
      <div class="op-toast--content">
        <p>{{ text.message }}</p>
        <button type="button" class="button -small" (click)="reload()">{{ text.reload }}</button>
      </div>
    </div>
  `,
})
export class DeferredPageErrorComponent {
  private readonly i18n = inject(I18nService);

  readonly text = {
    message: this.i18n.t('js.error.deferred_content_loading'),
    reload: this.i18n.t('js.error.deferred_content_reload'),
  };

  reload():void {
    window.location.reload();
  }
}
