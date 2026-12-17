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
  ChangeDetectionStrategy,
  ChangeDetectorRef,
  Component,
  HostListener,
  Input,
  inject,
} from '@angular/core';
import { WorkPackageResource } from 'core-app/features/hal/resources/work-package-resource';
import { HalResource } from 'core-app/features/hal/resources/hal-resource';
import { CallableHalLink } from 'core-app/features/hal/hal-link/hal-link';
import { IOPFieldSchema } from 'core-app/features/hal/interfaces';
import { HalResourceService } from 'core-app/features/hal/services/hal-resource.service';
import isNewResource from 'core-app/features/hal/helpers/is-new-resource';
import { ApiV3Service } from 'core-app/core/apiv3/api-v3.service';
import { I18nService } from 'core-app/core/i18n/i18n.service';
import {
  HalResourceEditingService,
} from 'core-app/shared/components/fields/edit/services/hal-resource-editing.service';
import {
  WorkPackageNotificationService,
} from 'core-app/features/work-packages/services/notifications/work-package-notification.service';
import { ToastService } from 'core-app/shared/components/toaster/toast.service';
import { SelectionControl } from 'core-app/shared/components/autocompleter/selection/selection-adapter';
import {
  createUserSelectionAdapter,
  userSelectionToResource,
} from 'core-app/shared/components/autocompleter/selection/user-selection';

@Component({
  selector: 'op-wp-card-assignee',
  templateUrl: './wp-card-assignee.component.html',
  styleUrls: ['./wp-card-assignee.component.sass'],
  changeDetection: ChangeDetectionStrategy.OnPush,
  standalone: false,
  host: {
    class: 'op-wp-card-assignee',
    '[class.op-wp-card-assignee_editing]': 'editing',
  },
})
export class WorkPackageCardAssigneeComponent {
  private readonly halEditing = inject(HalResourceEditingService);
  private readonly halResourceService = inject(HalResourceService);
  private readonly apiV3Service = inject(ApiV3Service);
  private readonly workPackageNotificationService = inject(WorkPackageNotificationService);
  private readonly toastService = inject(ToastService);
  private readonly I18n = inject(I18nService);
  private readonly cdRef = inject(ChangeDetectorRef);

  @Input() public workPackage:WorkPackageResource;

  @Input() public label = '';

  @Input() public altText = '';

  readonly selection = createUserSelectionAdapter();

  public editing = false;

  public url:string|null = null;

  public projectId:string|undefined;

  public required = false;

  private opening = false;

  // Clicks and keys inside belong to the assignee control, not to the card around it.
  @HostListener('click', ['$event'])
  @HostListener('dblclick', ['$event'])
  @HostListener('contextmenu', ['$event'])
  @HostListener('keydown', ['$event'])
  public stopAtCard(event:Event):void {
    event.stopPropagation();
  }

  public get assigneeName():string {
    return (this.workPackage.assignee as HalResource|null|undefined)?.name ?? '-';
  }

  public async edit():Promise<void> {
    if (this.editing || this.opening || isNewResource(this.workPackage)) {
      return;
    }

    this.opening = true;
    try {
      const change = this.halEditing.changeFor(this.workPackage);
      const form = await change.getForm();
      const field:IOPFieldSchema|undefined = form.schema.assignee;
      const href = (field?.allowedValues as CallableHalLink|undefined)?.$link?.href;

      if (!field?.writable || !href) {
        this.toastService.addError(this.I18n.t('js.work_packages.message_work_package_read_only'));
        return;
      }

      this.url = href;
      this.required = !!field.required;
      this.projectId = (this.workPackage.project as HalResource|undefined)?.id ?? undefined;
      this.selection.bridge.load(change.projectedResource.assignee);
      this.editing = true;
    } finally {
      this.opening = false;
      this.cdRef.markForCheck();
    }
  }

  public stop():void {
    this.editing = false;
    this.cdRef.markForCheck();
  }

  public onChange(raw:unknown, control?:SelectionControl):void {
    const result = this.selection.bridge.accept(raw, control);
    if (!result.ok) {
      return;
    }

    this.stop();
    const value = userSelectionToResource(result.value, {
      halResourceService: this.halResourceService,
      apiV3Service: this.apiV3Service,
    });
    const currentHref = (this.workPackage.assignee as HalResource|null|undefined)?.href ?? null;
    if ((value?.href ?? null) === currentHref) {
      return;
    }

    this.save(value);
  }

  private save(value:HalResource|null):void {
    const change = this.halEditing.changeFor(this.workPackage);
    const projected = change.projectedResource as unknown as { assignee:HalResource|null };
    projected.assignee = value;

    this.halEditing
      .save(change)
      .then(() => this.workPackageNotificationService.showSave(this.workPackage))
      .catch((e:unknown) => {
        change.reset('assignee');
        change.push();
        this.workPackageNotificationService.handleRawError(e, change.projectedResource);
      });
  }
}
