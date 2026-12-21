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

import type { Type } from '@angular/core';
import {
  LinkIconComponent,
  LockIconComponent,
  OpHierarchyIconComponent,
  OpSortByIconComponent,
  PlusIconComponent,
  TriangleDownIconComponent,
  XIconComponent,
} from '@openproject/octicons-angular';
import 'core-app/shared/shared.module';
import 'core-app/features/work-packages/openproject-work-packages.module';
import 'core-app/shared/components/autocompleter/openproject-autocompleter.module';
import { SortHeaderDirective } from 'core-app/features/work-packages/components/wp-table/sort-header/sort-header.directive';
import { WorkPackagesTableComponent } from 'core-app/features/work-packages/components/wp-table/wp-table.component';
import { WorkPackageInlineCreateComponent } from 'core-app/features/work-packages/components/wp-inline-create/wp-inline-create.component';
import { WorkPackageStatusButtonComponent } from 'core-app/features/work-packages/components/wp-buttons/wp-status-button/wp-status-button.component';
import { WorkPackageDetailsViewButtonComponent } from 'core-app/features/work-packages/components/wp-buttons/wp-details-view-button/wp-details-view-button.component';
import { ZenModeButtonComponent } from 'core-app/features/work-packages/components/wp-buttons/zen-mode-toggle-button/zen-mode-toggle-button.component';
import { DraggableAutocompleteComponent } from 'core-app/shared/components/autocompleter/draggable-autocomplete/draggable-autocomplete.component';
import { PrimerButtonLeadingVisualDirective, PrimerButtonTrailingActionDirective } from 'core-app/shared/components/primer/button.component';
import { OcticonOutletDirective } from 'core-app/shared/components/primer/octicon-outlet.directive';
import { PrimerIconButtonComponent } from 'core-app/shared/components/primer/icon-button.component';
import { WorkPackagesTableConfigMenuComponent } from 'core-app/features/work-packages/components/wp-table/config-menu/config-menu.component';

// Components declared in an NgModule only see the icons that module imports.
// An icon missing from that scope compiles silently and leaves an empty svg,
// and specs that build their own module scope cannot catch it. These checks
// read the scope the compiler gave each component from its real module.
interface ScopedDef { directiveDefs?:(() => { type:Type<unknown> }[])|{ type:Type<unknown> }[]|null }

function templateScope(component:Type<unknown>):Type<unknown>[] {
  const def = (component as unknown as { ɵcmp?:ScopedDef }).ɵcmp;
  if (!def || !('directiveDefs' in def)) {
    throw new Error(`${component.name} has no compiled template scope; Angular's internal shape changed`);
  }

  const defs = typeof def.directiveDefs === 'function' ? def.directiveDefs() : def.directiveDefs ?? [];
  return defs.map((d) => d.type);
}

describe('icons in NgModule template scopes', () => {
  it.each<[string, Type<unknown>, Type<unknown>[]]>([
    ['SortHeaderDirective', SortHeaderDirective, [OcticonOutletDirective, TriangleDownIconComponent, OpHierarchyIconComponent]],
    ['WorkPackagesTableComponent', WorkPackagesTableComponent, [OpSortByIconComponent]],
    ['WorkPackagesTableConfigMenuComponent', WorkPackagesTableConfigMenuComponent, [PrimerIconButtonComponent]],
    ['WorkPackageInlineCreateComponent', WorkPackageInlineCreateComponent, [PlusIconComponent, LinkIconComponent, PrimerButtonLeadingVisualDirective]],
    ['WorkPackageStatusButtonComponent', WorkPackageStatusButtonComponent, [LockIconComponent, TriangleDownIconComponent, PrimerButtonLeadingVisualDirective, PrimerButtonTrailingActionDirective]],
    ['WorkPackageDetailsViewButtonComponent', WorkPackageDetailsViewButtonComponent, [OcticonOutletDirective]],
    ['ZenModeButtonComponent', ZenModeButtonComponent, [OcticonOutletDirective]],
    ['DraggableAutocompleteComponent', DraggableAutocompleteComponent, [XIconComponent]],
  ])('gives %s the icons its template uses', (_name, component, expected) => {
    expect(templateScope(component)).toEqual(expect.arrayContaining(expected));
  });
});
