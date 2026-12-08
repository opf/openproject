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

import { AfterViewInit, Component, OnDestroy, input } from '@angular/core';
import {
  WorkPackageIsolatedQuerySpaceDirective,
} from 'core-app/features/work-packages/directives/query-space/wp-isolated-query-space.directive';
import { optionalStringAttribute, stringAttribute } from 'core-app/shared/helpers/angular/attribute-inputs';
import {
  WorkPackageSplitCreateContentComponent,
} from 'core-app/features/work-packages/routing/deferred-wp-content';

const splitCreateBodyClass = 'router--work-packages-partitioned-split-view-new';

// Turbo's non-morphing body swap on a redirect-driven visit can construct the new
// instance before the old one's ngOnDestroy fires. Without a count, the late
// remove() from the dying instance would wipe out the class the new, live
// instance already added (see the identical fix in wp-split-view-entry.component.ts).
let splitCreateInstanceCount = 0;

/**
 * An entry component to be rendered by Rails which opens an isolated query space
 * for the work package split create (create form in the split panel).
 */
@Component({
  hostDirectives: [WorkPackageIsolatedQuerySpaceDirective],
  imports: [WorkPackageSplitCreateContentComponent],
  template: `
    @defer (on immediate) {
      <op-wp-split-create-content [projectIdentifier]="projectIdentifier()" [type]="type()" [parentId]="parentId()" [resizerClass]="resizerClass()" />
    }
  `,
})
export class WorkPackageSplitCreateEntryComponent implements AfterViewInit, OnDestroy {
  readonly projectIdentifier = input(undefined, { transform: optionalStringAttribute() });
  readonly type = input(undefined, { transform: optionalStringAttribute() });
  readonly parentId = input(undefined, { transform: optionalStringAttribute() });
  readonly resizerClass = input('', { transform: stringAttribute('') });

  constructor() {
    splitCreateInstanceCount += 1;
    document.body.classList.add(splitCreateBodyClass);
  }

  ngAfterViewInit():void {
    // wp-new-split-view sets pageState = 'edited' unconditionally on mount,
    // which would block Turbo navigation in the split panel context.
    // Reset it here after all children have initialized.
    window.OpenProject.pageState = 'pristine';
  }

  ngOnDestroy():void {
    splitCreateInstanceCount -= 1;
    if (splitCreateInstanceCount <= 0) {
      document.body.classList.remove(splitCreateBodyClass);
    }
  }
}
