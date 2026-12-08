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

import { AfterViewInit, Component, input } from '@angular/core';
import { OpenprojectWorkPackagesModule } from 'core-app/features/work-packages/openproject-work-packages.module';
import type { WorkPackageTableConfigurationObject } from 'core-app/features/work-packages/components/wp-table/wp-table-configuration';
import type { QueryRequestParams } from 'core-app/features/work-packages/components/wp-query/url-params-helper';

@Component({
  selector: 'op-wp-split-view-content',
  imports: [OpenprojectWorkPackagesModule],
  template: `
    <op-wp-split-view [workPackageId]="workPackageId()"
      [activeTab]="activeTab()"
      [showTabs]="false"
      [resizerClass]="resizerClass()"
     />
  `,
})
export class WorkPackageSplitViewContentComponent {
  readonly workPackageId = input.required<string>();
  readonly activeTab = input.required<string>();
  readonly resizerClass = input.required<string>();
}

@Component({
  selector: 'op-wp-split-create-content',
  imports: [OpenprojectWorkPackagesModule],
  template: `
    <wp-new-split-view
      [stateParams]="{ projectPath: projectIdentifier(), type: type(), parent_id: parentId() }"
      [resizerClass]="resizerClass()"
    />
  `,
})
export class WorkPackageSplitCreateContentComponent implements AfterViewInit {
  readonly projectIdentifier = input<string>();
  readonly type = input<string>();
  readonly parentId = input<string>();
  readonly resizerClass = input.required<string>();

  ngAfterViewInit():void {
    // wp-new-split-view sets pageState = 'edited' unconditionally on mount,
    // which would block Turbo navigation in the split panel context.
    window.OpenProject.pageState = 'pristine';
  }
}

@Component({
  selector: 'op-wp-full-view-content',
  imports: [OpenprojectWorkPackagesModule],
  template: `
    <op-wp-full-view
      [workPackageId]="workPackageId()"
      [activeTab]="activeTab()"
    ></op-wp-full-view>
  `,
})
export class WorkPackageFullViewContentComponent {
  readonly workPackageId = input.required<string>();
  readonly activeTab = input.required<string>();
}

@Component({
  selector: 'op-wp-view-page-content',
  imports: [OpenprojectWorkPackagesModule],
  template: `
    <wp-view-page>
      <wp-list-view />
    </wp-view-page>
  `,
})
export class WorkPackageViewPageContentComponent {}

@Component({
  selector: 'op-wp-full-create-content',
  imports: [OpenprojectWorkPackagesModule],
  template: `
    <wp-new-full-view
      [stateParams]="{ type: type(), parent_id: parentId(), projectPath: projectIdentifier() }"
    ></wp-new-full-view>
  `,
})
export class WorkPackageFullCreateContentComponent {
  readonly type = input.required<string>();
  readonly parentId = input<string>();
  readonly projectIdentifier = input<string>();
}

@Component({
  selector: 'op-wp-full-copy-content',
  imports: [OpenprojectWorkPackagesModule],
  template: `
    <wp-copy-full-view
      [stateParams]="{ type: type(), parent_id: parentId(), projectPath: projectIdentifier(), copiedFromWorkPackageId: copiedFromWorkPackageId() }"
    ></wp-copy-full-view>
  `,
})
export class WorkPackageFullCopyContentComponent {
  readonly type = input.required<string>();
  readonly copiedFromWorkPackageId = input.required<string>();
  readonly parentId = input<string>();
  readonly projectIdentifier = input<string>();
}

@Component({
  selector: 'op-wp-embedded-table-content',
  imports: [OpenprojectWorkPackagesModule],
  template: `
    <wp-embedded-table [queryId]="queryId()"
                       [queryProps]="queryProps()"
                       [initialLoadingIndicator]="initialLoadingIndicator()"
                       [configuration]="configuration()" />
  `,
})
export class WorkPackageEmbeddedTableContentComponent {
  readonly queryId = input<string>();
  readonly queryProps = input<Partial<QueryRequestParams>>({});
  readonly configuration = input.required<WorkPackageTableConfigurationObject>();
  readonly initialLoadingIndicator = input(true);
}
