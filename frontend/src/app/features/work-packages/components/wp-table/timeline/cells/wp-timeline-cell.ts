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

import { runCleanup } from 'core-app/shared/helpers/angular/owned-ui-cleanup';
import { WorkPackageResource } from 'core-app/features/hal/resources/work-package-resource';
import { States } from 'core-app/core/states/states.service';
import { Injector } from '@angular/core';
import { LoadingIndicatorService } from 'core-app/core/loading-indicator/loading-indicator.service';

import { HalResourceEditingService } from 'core-app/shared/components/fields/edit/services/hal-resource-editing.service';
import { HalEventsService } from 'core-app/features/hal/services/hal-events.service';
import { WorkPackageNotificationService } from 'core-app/features/work-packages/services/notifications/work-package-notification.service';
import { lazyInject } from 'core-app/shared/helpers/angular/lazy-inject';
import { SchemaCacheService } from 'core-app/core/schemas/schema-cache.service';
import { registerWorkPackageMouseHandler } from './wp-timeline-cell-mouse-handler';
import { TimelineMilestoneCellRenderer } from './timeline-milestone-cell-renderer';
import { TimelineCellRenderer } from './timeline-cell-renderer';
import { WorkPackageCellLabels } from './wp-timeline-cell-labels';
import { RenderInfo } from '../wp-timeline';
import { WorkPackageTimelineTableController } from '../container/wp-timeline-container.directive';

export class WorkPackageTimelineCell {
  readonly halEditing = lazyInject(HalResourceEditingService, { injector: () => this.injector });

  readonly halEvents = lazyInject(HalEventsService, { injector: () => this.injector });

  readonly notificationService = lazyInject(WorkPackageNotificationService, { injector: () => this.injector });

  readonly states = lazyInject(States, { injector: () => this.injector });

  readonly loadingIndicator = lazyInject(LoadingIndicatorService, { injector: () => this.injector });

  readonly schemaCache = lazyInject(SchemaCacheService, { injector: () => this.injector });

  private unregisterMouseHandler:() => void = () => undefined;

  private wpElement:HTMLDivElement|null = null;

  private elementShape:string;

  private labels:WorkPackageCellLabels;

  constructor(public readonly injector:Injector,
    public workPackageTimeline:WorkPackageTimelineTableController,
    public renderers:{ milestone:TimelineMilestoneCellRenderer, generic:TimelineCellRenderer },
    public latestRenderInfo:RenderInfo,
    public classIdentifier:string,
    public workPackageId:string) {
  }

  getMarginLeftOfLeftSide():number {
    const renderer = this.cellRenderer(this.latestRenderInfo.workPackage);
    return renderer.getMarginLeftOfLeftSide(this.latestRenderInfo);
  }

  getMarginLeftOfRightSide():number {
    const renderer = this.cellRenderer(this.latestRenderInfo.workPackage);
    return renderer.getMarginLeftOfRightSide(this.latestRenderInfo);
  }

  getPaddingLeftForIncomingRelationLines():number {
    const renderer = this.cellRenderer(this.latestRenderInfo.workPackage);
    return renderer.getPaddingLeftForIncomingRelationLines(this.latestRenderInfo);
  }

  getPaddingRightForOutgoingRelationLines():number {
    const renderer = this.cellRenderer(this.latestRenderInfo.workPackage);
    return renderer.getPaddingRightForOutgoingRelationLines(this.latestRenderInfo);
  }

  canConnectRelations():boolean {
    const wp = this.latestRenderInfo.workPackage;
    if (this.schemaCache().of(wp).isMilestone) {
      return wp.date != null;
    }

    return wp.startDate != null || wp.dueDate != null;
  }

  public clear() {
    runCleanup(this.unregisterMouseHandler);
    this.unregisterMouseHandler = () => undefined;
    if (this.cellElement) {
      this.cellElement.innerHTML = '';
    }

    this.wpElement = null;
  }

  /**
   * Removes just the cell's own rendered element (and its interaction handler), leaving
   * sibling content a renderer manages independently - like the baseline bar/connector or
   * the children-duration bar - untouched. Those self-manage their own lifecycle on the next
   * render pass, and must survive a work package becoming temporarily non-displayable (e.g.
   * a milestone losing its date), unlike `clear()`, which fully vacates the cell for reuse.
   */
  private clearMainElement() {
    runCleanup(this.unregisterMouseHandler);
    this.unregisterMouseHandler = () => undefined;
    this.wpElement?.remove();
    this.wpElement = null;
  }

  private get cellContainer() {
    return this.workPackageTimeline.timelineBody;
  }

  private get cellElement() {
    return this.cellContainer.querySelector<HTMLTableCellElement>(`.${this.classIdentifier}`);
  }

  private lazyInit(renderer:TimelineCellRenderer, renderInfo:RenderInfo):Promise<void> {
    const body = this.workPackageTimeline.timelineBody;
    const cell = this.cellElement;

    if (!cell) {
      return Promise.reject('uninitialized');
    }

    const wasRendered = this.wpElement !== null && body.contains(this.wpElement);

    // If already rendered with correct shape, ignore
    if (wasRendered && this.elementShape === renderer.type) {
      return Promise.resolve();
    }

    runCleanup(this.unregisterMouseHandler);
    this.unregisterMouseHandler = () => undefined;

    // Remove the element first if we're redrawing
    if (!renderInfo.isDuplicatedCell) {
      this.clear();
    }

    // Render the given element
    this.wpElement = renderer.render(renderInfo);
    this.labels = renderer.createAndAddLabels(renderInfo, this.wpElement);
    this.elementShape = renderer.type;

    // Register the element
    cell.append(this.wpElement);

    // Allow editing if editable
    if (renderer.canMoveDates(renderInfo.workPackage)) {
      this.wpElement.classList.add('-editable');

      this.unregisterMouseHandler = registerWorkPackageMouseHandler(
        this.injector,
        () => this.latestRenderInfo,
        this.workPackageTimeline,
        this.halEditing(),
        this.halEvents(),
        this.notificationService(),
        this.loadingIndicator(),
        cell,
        this.wpElement,
        this.labels,
        renderer,
        renderInfo,
      );
    }

    return Promise.resolve();
  }

  private cellRenderer(workPackage:WorkPackageResource):TimelineCellRenderer {
    if (this.schemaCache().of(workPackage).isMilestone) {
      return this.renderers.milestone;
    }

    return this.renderers.generic;
  }

  public refreshView(renderInfo:RenderInfo) {
    const table = this.workPackageTimeline.workPackageTable;
    const alive = () => !this.workPackageTimeline.destroyRef.destroyed && !table.destroyed
      && this.workPackageTimeline.workPackageTable === table;
    if (!alive()) return;
    this.latestRenderInfo = renderInfo;

    const renderer = this.cellRenderer(renderInfo.workPackage);

    // Render initial element if necessary
    this.lazyInit(renderer, renderInfo)
      .then(() => {
        if (!alive() || !this.wpElement) return;
        // Render the upgrade from renderInfo
        const shouldBeDisplayed = renderer.update(
          this.wpElement,
          this.labels,
          renderInfo,
        );

        if (!shouldBeDisplayed) {
          this.clearMainElement();
        }
      })
      .catch(() => null);
  }
}
