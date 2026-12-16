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

import {
  Directive,
  effect,
  inject,
  input,
  inputBinding,
  untracked,
  ViewContainerRef,
} from '@angular/core';
import { OcticonComponentType, SVGSize } from '@openproject/octicons-angular';

@Directive({ host: { '[class]': 'opOcticonOutletClass()' } })
class OcticonOutletClassDirective {
  readonly opOcticonOutletClass = input<string|null|undefined>();
}

/**
 * Renders an icon component chosen at runtime, e.g. one carried by a menu
 * item. Unlike `NgComponentOutlet`, it also puts `iconClass` on the icon.
 *
 *   <ng-container [opOcticonOutlet]="item.octicon" [iconClass]="item.octiconClass" />
 */
@Directive({ selector: '[opOcticonOutlet]' })
export class OcticonOutletDirective {
  private readonly viewContainer = inject(ViewContainerRef);

  readonly opOcticonOutlet = input.required<OcticonComponentType|null|undefined>();
  readonly size = input<SVGSize>('small');
  readonly iconClass = input<string|null|undefined>();

  constructor() {
    effect(() => {
      const icon = this.opOcticonOutlet();
      untracked(() => this.render(icon));
    });
  }

  private render(icon:OcticonComponentType|null|undefined):void {
    this.viewContainer.clear();
    if (!icon) return;

    this.viewContainer.createComponent(icon, {
      bindings: [inputBinding('size', this.size)],
      directives: [
        { type: OcticonOutletClassDirective, bindings: [inputBinding('opOcticonOutletClass', this.iconClass)] },
      ],
    });
  }
}
