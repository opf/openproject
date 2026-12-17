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

import { booleanAttribute, ChangeDetectionStrategy, Component, contentChild, Directive, inject, input } from '@angular/core';
import type { OcticonComponentType } from '@openproject/octicons-angular';
import { I18nService } from 'core-app/core/i18n/i18n.service';
import {
  BlankslateActionComponent,
  BlankslateComponent,
  BlankslateDescriptionComponent,
  BlankslateHeadingComponent,
  BlankslateHeadingLevel,
  BlankslateIconComponent,
  BlankslateImageComponent,
} from './blankslate.component';
import { OcticonOutletDirective } from '../primer/octicon-outlet.directive';

@Directive({ selector: '[opNoResultsAction]' })
export class NoResultsActionDirective {}

@Component({
  selector: 'op-no-results',
  templateUrl: './no-results.component.html',
  imports: [
    BlankslateComponent,
    BlankslateIconComponent,
    BlankslateImageComponent,
    BlankslateHeadingComponent,
    BlankslateDescriptionComponent,
    BlankslateActionComponent,
    OcticonOutletDirective,
  ],
  host: { class: 'd-block' },
})
export class NoResultsComponent {
  private readonly i18n = inject(I18nService);

  readonly icon = input<OcticonComponentType>();
  readonly image = input<string>();
  readonly imageSize = input(56);
  readonly title = input(this.i18n.t('js.label_no_data'));
  readonly message = input<string>();
  readonly headingLevel = input<BlankslateHeadingLevel>(3);
  readonly spacious = input(false, { transform: booleanAttribute });

  protected readonly noResultsAction = contentChild(NoResultsActionDirective);
}
