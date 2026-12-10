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

import { lastValueFrom } from 'rxjs';
import { WorkPackageResource } from 'core-app/features/hal/resources/work-package-resource';
import { States } from 'core-app/core/states/states.service';
import { Injectable, inject } from '@angular/core';
import { PathHelperService } from 'core-app/core/path-helper/path-helper.service';
import { WorkPackageNotificationService } from 'core-app/features/work-packages/services/notifications/work-package-notification.service';
import { ApiV3Service } from 'core-app/core/apiv3/api-v3.service';
import { HalEventsService } from 'core-app/features/hal/services/hal-events.service';
import { HalResource } from 'core-app/features/hal/resources/hal-resource';

export interface ChangeParentOptions {
  reportError?:boolean;
  notify?:boolean;
  /** Passed on with the association event, so that the sender can recognize its own change. */
  origin?:unknown;
  // request a minimal response from the API
  response?:'minimal';
}

@Injectable()
export class WorkPackageRelationsHierarchyService {
  protected states = inject(States);
  protected halEvents = inject(HalEventsService);
  protected notificationService = inject(WorkPackageNotificationService);
  protected pathHelper = inject(PathHelperService);
  protected apiV3Service = inject(ApiV3Service);


  public changeParent(workPackage:WorkPackageResource, parentId:string|null, options:ChangeParentOptions = {}) {
    const payload:{ lockVersion:number, _links?:{ parent:{ href:string|null } } } = {
      lockVersion: workPackage.lockVersion,
    };

    if (parentId) {
      payload._links = {
        parent: {
          href: this.apiV3Service.work_packages.id(parentId).path,
        },
      };
    } else {
      payload._links = {
        parent: {
          href: null,
        },
      };
    }

    return workPackage
      .changeParent(payload, ...(options.response == 'minimal' ? [{ Prefer: 'return=minimal' }] : []))
      .then((wp:WorkPackageResource) => {
        // the minimal response currently doesn't contain anything, so we
        // skip updating the cache.
        if (options.response != 'minimal') {
          void this
            .apiV3Service
            .work_packages
            .cache
            .updateWorkPackage(wp);
        }
        if (options.notify !== false) {
          // FIXME: No implementation of HalResourceNotificationService#showSave uses its first argument.
          //        We should just remove it.
          if (options.response == 'minimal') {
            this.notificationService.showSave({} as WorkPackageResource);
          } else {
            this.notificationService.showSave(wp);
           }
        }
        this.halEvents.push(workPackage, {
          eventType: 'association',
          relatedWorkPackage: parentId,
          relationType: 'parent',
          origin: options.origin,
        });

        return wp;
      })
      .catch((error:unknown) => {
        if (options.reportError !== false) this.notificationService.handleRawError(error, workPackage);
        return Promise.reject(error);
      });
  }

  public removeParent(workPackage:WorkPackageResource) {
    return this.changeParent(workPackage, null);
  }

  public addExistingChildWp(workPackage:WorkPackageResource, childWpId:string):Promise<WorkPackageResource> {
    return lastValueFrom(this
      .apiV3Service
      .work_packages
      .id(childWpId)
      .get(), { defaultValue: undefined })
      .then((wpToBecomeChild:WorkPackageResource|undefined) => this.changeParent(wpToBecomeChild!, workPackage.id)
        .then((wp) => {
          // Reload work package
          this
            .apiV3Service
            .work_packages
            .id(workPackage)
            .refresh();

          this.halEvents.push(workPackage, {
            eventType: 'association',
            relatedWorkPackage: wpToBecomeChild!.id!,
            relationType: 'child',
          });

          return wp;
        }));
  }

  public removeChild(childWorkPackage:WorkPackageResource) {
    return childWorkPackage.$load().then(() => {
      const parentWorkPackage = childWorkPackage.parent;
      return childWorkPackage.changeParent({
        _links: {
          parent: {
            href: null,
          },
        },
        lockVersion: childWorkPackage.lockVersion,
      }).then((wp) => {
        if (parentWorkPackage) {
          void this
            .apiV3Service
            .work_packages
            .id(parentWorkPackage)
            .refresh()
            .then((parent) => {
              if (!parent) {
                return;
              }

              this.halEvents.push(parent, {
                eventType: 'association',
                relatedWorkPackage: null,
                relationType: 'child',
              });
            });
        }

        this
          .apiV3Service
          .work_packages
          .cache
          .updateWorkPackage(wp);
      })
        .catch((error) => {
          this.notificationService.handleRawError(error, childWorkPackage);
          return Promise.reject(error);
        });
    });
  }
}
