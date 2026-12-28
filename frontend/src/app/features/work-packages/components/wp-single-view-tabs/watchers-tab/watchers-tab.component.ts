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
  Component,
  inject,
  Input,
  OnDestroy,
  OnInit,
} from '@angular/core';
import { skip } from 'rxjs/operators';
import { renderStreamMessage, type TurboSubmitEndEvent } from '@hotwired/turbo';

import { WorkPackageResource } from 'core-app/features/hal/resources/work-package-resource';
import { HalResource } from 'core-app/features/hal/resources/hal-resource';
import { PathHelperService } from 'core-app/core/path-helper/path-helper.service';
import { ApiV3Service } from 'core-app/core/apiv3/api-v3.service';
import { TurboRequestsService } from 'core-app/core/turbo/turbo-requests.service';
import { CurrentUserService } from 'core-app/core/current-user/current-user.service';
import { UntilDestroyedMixin } from 'core-app/shared/helpers/angular/until-destroyed.mixin';
import {
  WorkPackageWatchersService,
} from 'core-app/features/work-packages/components/wp-single-view-tabs/watchers-tab/wp-watchers.service';

@Component({
  templateUrl: './watchers-tab.html',
  changeDetection: ChangeDetectionStrategy.OnPush,
  // eslint-disable-next-line @angular-eslint/component-selector
  selector: 'wp-watchers-tab',
  standalone: false,
})
export class WorkPackageWatchersTabComponent extends UntilDestroyedMixin implements OnInit, OnDestroy {
  readonly pathHelper = inject(PathHelperService);
  readonly apiV3Service = inject(ApiV3Service);
  readonly wpWatchersService = inject(WorkPackageWatchersService);
  readonly turboRequests = inject(TurboRequestsService);
  readonly currentUserService = inject(CurrentUserService);

  public turboFrameSrc:string;
  public workPackageId:string;

  @Input() public workPackage:WorkPackageResource;

  // Keeps the watch/unwatch button and the full-view tab badge in sync after
  // an add/remove that happened entirely on the rails side.
  private readonly submitEndListener = (event:TurboSubmitEndEvent):void => this.updateFrontendData(event);

  ngOnInit() {
    this.workPackageId = this.workPackage.id!;
    this.turboFrameSrc = this.buildTurboFrameSrc();

    document.addEventListener('turbo:submit-end', this.submitEndListener);

    // wp-watcher-button toggles watch/unwatch outside of this frame entirely,
    // so reload whenever the work package resource changes.
    this
      .apiV3Service
      .work_packages
      .id(this.workPackageId)
      .requireAndStream()
      .pipe(
        skip(1),
        this.untilDestroyed(),
      )
      .subscribe((wp) => {
        // Keep the @Input in sync: it's otherwise only set once by the parent.
        this.workPackage = wp;
        this.updateWatchersTabAndCounter();
      });
  }

  ngOnDestroy() {
    super.ngOnDestroy();

    document.removeEventListener('turbo:submit-end', this.submitEndListener);
  }

  protected buildTurboFrameSrc():string {
    const baseUrl = window.location.origin;
    const url = new URL(`${this.pathHelper.staticBase}/work_packages/${this.workPackageId}/watchers_tab`, baseUrl);

    return url.toString();
  }

  private updateFrontendData(event:TurboSubmitEndEvent):void {
    const form = event.detail.formSubmission.formElement;
    if (!form.dataset?.updateWorkPackage) {
      return;
    }

    // Not gated on event.detail.success: a multi-watcher add can come back as
    // a 422 (some users failed) while the current user was still added, so
    // the toggle button still needs re-checking against the actual list.
    void this
      .wpWatchersService
      .require(this.workPackage, true)
      .then((watchers) => this.refreshIfWatchStateIsStale(watchers));
  }

  private refreshIfWatchStateIsStale(watchers:HalResource[]):void {
    const isWatching = watchers.some((watcher) => watcher.id === this.currentUserService.userId);

    if (isWatching !== Object.hasOwn(this.workPackage, 'unwatch')) {
      void this.apiV3Service.work_packages.id(this.workPackageId).refresh();
    }
  }

  private updateWatchersTabAndCounter():void {
    // requestStream shares an AbortController per requestId (= the URL here), so a
    // second call in quick succession (e.g. watch immediately followed by unwatch)
    // aborts the first. TurboRequestsService deliberately still rejects on abort;
    // it's an expected outcome here, not a real failure.
    void this
      .turboRequests
      .requestStream(this.turboFrameSrc)
      .then((result) => renderStreamMessage(result.html))
      .catch((error) => this.ignoreAbortError(error));

    const url = this.pathHelper.workPackageUpdateCounterPath(this.workPackageId, 'watchers');
    void this.turboRequests.request(url).catch((error) => this.ignoreAbortError(error));
  }

  private ignoreAbortError(error:unknown):void {
    if (error instanceof DOMException && error.name === 'AbortError') {
      return;
    }

    throw error;
  }
}
