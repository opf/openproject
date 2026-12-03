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

import { AfterViewInit, OnDestroy, ChangeDetectionStrategy, Component, DestroyRef, ElementRef, Injector, inject } from '@angular/core';
import { I18nService } from 'core-app/core/i18n/i18n.service';
import {
  IToast,
  ToastService,
} from 'core-app/shared/components/toaster/toast.service';
import { WorkPackageResource } from 'core-app/features/hal/resources/work-package-resource';
import moment, { Moment } from 'moment';
import {
  filter,
  switchMap,
  take,
} from 'rxjs/operators';
import {
  input,
  InputState,
} from '@openproject/reactivestates';
import { WorkPackageTable } from 'core-app/features/work-packages/components/wp-fast-table/wp-fast-table';
import { WorkPackageTimelineCellsRenderer } from 'core-app/features/work-packages/components/wp-table/timeline/cells/wp-timeline-cells-renderer';
import { States } from 'core-app/core/states/states.service';
import { WorkPackageViewTimelineService } from 'core-app/features/work-packages/routing/wp-view-base/view-services/wp-view-timeline.service';
import { WorkPackageViewBaselineService } from 'core-app/features/work-packages/routing/wp-view-base/view-services/wp-view-baseline.service';
import { WorkPackageRelationsService } from 'core-app/features/work-packages/components/wp-relations/wp-relations.service';
import { WorkPackageViewHierarchiesService } from 'core-app/features/work-packages/routing/wp-view-base/view-services/wp-view-hierarchy.service';
import { WorkPackageTimelineCell } from 'core-app/features/work-packages/components/wp-table/timeline/cells/wp-timeline-cell';
import { selectorTimelineSide } from 'core-app/features/work-packages/components/wp-table/wp-table-scroll-sync';
import {
  debugLog,
  timeOutput,
} from 'core-app/shared/helpers/debug_output';
import { WorkPackageNotificationService } from 'core-app/features/work-packages/services/notifications/work-package-notification.service';
import {
  combineLatest,
  firstValueFrom,
  Observable,
  ReplaySubject,
} from 'rxjs';
import { WorkPackagesTableComponent } from 'core-app/features/work-packages/components/wp-table/wp-table.component';
import {
  groupIdFromIdentifier,
  groupTypeFromIdentifier,
} from 'core-app/features/work-packages/components/wp-fast-table/builders/modes/grouped/grouped-rows-helpers';
import { WorkPackageViewCollapsedGroupsService } from 'core-app/features/work-packages/routing/wp-view-base/view-services/wp-view-collapsed-groups.service';
import { IsolatedQuerySpace } from 'core-app/features/work-packages/directives/query-space/isolated-query-space';
import { HalEventsService } from 'core-app/features/hal/services/hal-events.service';
import {
  calculateDaySpan,
  getPixelPerDayForZoomLevel,
  requiredPixelMarginLeft,
  timelineElementCssClass,
  timelineHeaderSelector,
  timelineMarkerSelectionStartClass,
  TimelineViewParameters,
  zoomLevelOrder,
} from '../wp-timeline';
import { WeekdayService } from 'core-app/core/days/weekday.service';
import { DayResourceService } from 'core-app/core/state/days/day.service';
import { takeUntilDestroyed } from '@angular/core/rxjs-interop';
import { TableUiWork } from 'core-app/features/work-packages/components/wp-fast-table/table-ui-work';
import { onDestroySafely, runCleanup } from 'core-app/shared/helpers/angular/owned-ui-cleanup';
import { IDay } from 'core-app/core/state/days/day.model';
import { HalResource } from 'core-app/features/hal/resources/hal-resource';

@Component({
  // eslint-disable-next-line @angular-eslint/component-selector
  selector: 'wp-timeline-container',
  templateUrl: './wp-timeline-container.html',
  standalone: false,
  // TODO: This component has been partially migrated to be zoneless-compatible.
  // After testing, this should be updated to ChangeDetectionStrategy.OnPush.
  // eslint-disable-next-line @angular-eslint/prefer-on-push-component-change-detection
  changeDetection: ChangeDetectionStrategy.Eager,
})
// eslint-disable-next-line @angular-eslint/component-class-suffix
export class WorkPackageTimelineTableController implements AfterViewInit, OnDestroy {
  readonly injector = inject(Injector);
  readonly destroyRef = inject(DestroyRef);
  private readonly tables = new ReplaySubject<WorkPackageTable>(1);
  readonly tables$:Observable<WorkPackageTable> = this.tables.asObservable();
  private uiWork:TableUiWork;
  private releaseAttachment:() => void = () => undefined;
  private elementRef = inject<ElementRef<HTMLElement>>(ElementRef);
  private states = inject(States);
  wpTableComponent = inject(WorkPackagesTableComponent);
  private toastService = inject(ToastService);
  private wpTableTimeline = inject(WorkPackageViewTimelineService);
  private wpTableBaseline = inject(WorkPackageViewBaselineService);
  private notificationService = inject(WorkPackageNotificationService);
  private wpRelations = inject(WorkPackageRelationsService);
  private wpTableHierarchies = inject(WorkPackageViewHierarchiesService);
  private halEvents = inject(HalEventsService);
  private querySpace = inject(IsolatedQuerySpace);
  readonly I18n = inject(I18nService);
  private workPackageViewCollapsedGroupsService = inject(WorkPackageViewCollapsedGroupsService);
  private weekdaysService = inject(WeekdayService);
  private daysService = inject(DayResourceService);

  private element:HTMLElement;

  private table:WorkPackageTable;

  get workPackageTable():WorkPackageTable {
    return this.table;
  }

  set workPackageTable(table:WorkPackageTable) {
    if (this.destroyRef.destroyed || table.destroyed || this.table === table) return;
    this.releaseAttachment();
    this.table = table;
    const uiWork = this.uiWork = new TableUiWork(table.destroyRef, () => this.attachedTo(table));
    const scrollContainer = this.getParentScrollContainer();
    const reportDaysError = this.notificationService.handleRawError.bind(this.notificationService);
    const onResize = () => {
      if (this.attachedTo(table)) this.refreshRequest.putValue(undefined);
    };
    const onScroll = () => {
      if (!this.initialized || !this.attachedTo(table)) return;
      void this.requireNonWorkingDays(
        this.getFirstDayInViewport().format('YYYY-MM-DD'),
        this.getLastDayInViewport().format('YYYY-MM-DD'),
        table,
      ).catch(reportDaysError);
    };
    window.addEventListener('wp-resize.timeline', onResize);
    scrollContainer.addEventListener('scroll', onScroll);
    const cleanup = () => {
      uiWork.cancel();
      this.disposeCells();
      this.disposeSelectionMode();
      runCleanup(() => this.resetCursor());
      runCleanup(() => window.removeEventListener('wp-resize.timeline', onResize));
      runCleanup(() => scrollContainer.removeEventListener('scroll', onScroll));
    };
    const unregister = onDestroySafely(table.destroyRef, cleanup);
    this.releaseAttachment = () => {
      cleanup();
      if (!table.destroyed) runCleanup(unregister);
    };
    this.tables.next(table);
  }

  get destroyed():boolean {
    return this.destroyRef.destroyed || this.workPackageTable?.destroyed === true;
  }

  private attachedTo(table:WorkPackageTable):boolean {
    return !this.destroyRef.destroyed && !table.destroyed && this.workPackageTable === table;
  }

  ngOnDestroy():void {
    this.releaseAttachment();
    this.disposeCells();
    this.disposeSelectionMode();
    this.tables.complete();
  }

  private _viewParameters:TimelineViewParameters = new TimelineViewParameters();

  public disableViewParamsCalculation = false;

  public workPackageIdOrder:RenderedWorkPackage[] = [];

  private renderers:Record<string, (vp:TimelineViewParameters) => void> = {};

  private cellsRenderer = new WorkPackageTimelineCellsRenderer(this.injector, this);

  public outerContainer:HTMLElement;

  public timelineBody:HTMLElement;

  private releaseSelectionEscape:() => void = () => undefined;

  private selectionParams:{ notification:IToast|null } = {
    notification: null,
  };

  private text:{ selectionMode:string };

  private refreshRequest = input<void>();

  private collapsedGroupsCellsMap:Record<string, WorkPackageTimelineCell[]> = {};

  private orderedRows:RenderedWorkPackage[] = [];

  get commonPipes() {
    return <T>(source:Observable<T>) => this.tables$.pipe(
      switchMap((table) => source.pipe(
        takeUntilDestroyed(table.destroyRef),
        filter(() => this.attachedTo(table) && this.initialized && this.wpTableTimeline.isVisible),
      )),
      takeUntilDestroyed(this.destroyRef),
    );
  }

  get workPackagesWithGroupHeaderCell():RenderedWorkPackage[] {
    const tableWorkPackages = this.querySpace.results.value!.elements;
    const wpsWithGroupHeaderCell = tableWorkPackages
      .filter((tableWorkPackage) => this.shouldBeShownInCollapsedGroupHeaders(tableWorkPackage))
      .map((tableWorkPackage) => tableWorkPackage.id);
    const workPackagesWithGroupHeaderCell = this.orderedRows.filter((row) => wpsWithGroupHeaderCell.includes(row.workPackageId) && !this.workPackageIdOrder.includes(row));

    return workPackagesWithGroupHeaderCell;
  }

  ngAfterViewInit() {
    if (this.destroyRef.destroyed) return;
    this.element = this.elementRef.nativeElement;

    this.text = {
      selectionMode: this.I18n.t('js.gantt_chart.selection_mode.notification'),
    };

    // Get the outer container for width computation
    this.outerContainer = this.element.querySelector('.wp-table-timeline--outer')!;
    this.timelineBody = this.element.querySelector('.wp-table-timeline--body')!;

    // Register this instance to the table
    this.wpTableComponent.registerTimeline(this, this.timelineBody);

    combineLatest([
      this.querySpace.tableRendered.values$(),
      this.refreshRequest.changes$(),
      this.wpTableTimeline.live$(),
      this.weekdaysService.loadWeekdays(),
    ]).pipe(
      this.commonPipes,
    )
      .subscribe(([orderedRows]) => {
        // Remember all visible rows in their order of appearance.
        this.workPackageIdOrder = orderedRows.filter((row:RenderedWorkPackage) => !row.hidden);
        this.orderedRows = orderedRows;
        this.refreshView();
      });

    this.setupManageCollapsedGroupHeaderCells();
  }

  public nonWorkingDays:IDay[] = [];

  workPackageCells(wpId:string):WorkPackageTimelineCell[] {
    return this.cellsRenderer.getCellsFor(wpId);
  }

  /**
   * Return the index of a given row by its class identifier
   */
  workPackageIndex(classIdentifier:string):number {
    return this.workPackageIdOrder.findIndex((el) => el.classIdentifier === classIdentifier);
  }

  onRefreshRequested(name:string, callback:(vp:TimelineViewParameters) => void):() => void {
    if (this.destroyRef.destroyed) return () => undefined;
    this.renderers[name] = callback;
    return () => {
      if (this.renderers[name] === callback) delete this.renderers[name];
    };
  }

  getAbsoluteLeftCoordinates():number {
    const rect = this.element.getBoundingClientRect();
    return rect.left + window.pageXOffset;
  }

  getParentScrollContainer() {
    return this.outerContainer.closest<HTMLElement>(selectorTimelineSide)!;
  }

  get viewParameters():TimelineViewParameters {
    return this._viewParameters;
  }

  get inHierarchyMode():boolean {
    return this.wpTableHierarchies.isEnabled;
  }

  get initialized():boolean {
    return this.workPackageTable && this.querySpace.tableRendered.hasValue();
  }

  refreshView() {
    const table = this.workPackageTable;
    if (!table || !this.attachedTo(table) || !this.initialized) return;
    const uiWork = this.uiWork;
    const reportDaysError = this.notificationService.handleRawError.bind(this.notificationService);
    if (!this.wpTableTimeline.isVisible) {
      debugLog('refreshView() requested, but TL is invisible.');
      return;
    }

    if (this.wpTableTimeline.isAutoZoom()) {
      // Update autozoom level
      this.applyAutoZoomLevel();
    } else {
      this._viewParameters.settings.zoomLevel = this.wpTableTimeline.zoomLevel;
      this.wpTableTimeline.appliedZoomLevel = this.wpTableTimeline.zoomLevel;
    }

    timeOutput('refreshView() in timeline container', async () => {
      // Reset the width of the outer container if its content shrinks
      this.outerContainer.style.setProperty('width', 'auto');

      this.calculateViewParams(this._viewParameters);

      try {
        await this.requireNonWorkingDays(
          this.getFirstDayInViewport().format('YYYY-MM-DD'),
          this.getLastDayInViewport().format('YYYY-MM-DD'),
          table,
        );
      } catch (error:unknown) {
        reportDaysError(error);
        return;
      }
      if (!this.attachedTo(table)) return;

      // Update all cells
      this.cellsRenderer.refreshAllCells();

      Object.entries(this.renderers).forEach(([key, cb]) => {
        debugLog(`Refreshing timeline member ${key}`);
        cb(this._viewParameters);
      });

      this.refreshCollapsedGroupsHeaderCells(this.collapsedGroupsCellsMap, this.cellsRenderer);

      // Calculate overflowing width to set to outer container
      // required to match width in all child divs.
      // The header is the only one reliable, as it already has the final width.
      const currentWidth = this.element.querySelector(timelineHeaderSelector)!.scrollWidth;
      this.outerContainer.style.setProperty('width', `${currentWidth}px`);

      // Mark rendering event in a timeout to give DOM some time
      uiWork.task(() => {
        this.querySpace.timelineRendered.next(null);
      });
    });
  }

  startAddRelationPredecessor(start:WorkPackageResource) {
    this.activateSelectionMode(start.id!, (end) => {
      this.wpRelations
        .addCommonRelation(start.id!, 'follows', end.id!)
        .then(() => {
          this.halEvents.push(start, {
            eventType: 'association',
            relatedWorkPackage: end.id!,
            relationType: 'follows',
          });
        })
        .catch((error:unknown) => this.notificationService.handleRawError(error, end));
    });
  }

  startAddRelationFollower(start:WorkPackageResource) {
    this.activateSelectionMode(start.id!, (end) => {
      this.wpRelations
        .addCommonRelation(start.id!, 'precedes', end.id!)
        .then(() => {
          this.halEvents.push(start, {
            eventType: 'association',
            relatedWorkPackage: end.id!,
            relationType: 'precedes',
          });
        })
        .catch((error:unknown) => this.notificationService.handleRawError(error, end));
    });
  }

  getFirstDayInViewport() {
    const outerContainer = this.getParentScrollContainer();
    const { scrollLeft } = outerContainer;
    const nonVisibleDaysLeft = Math.floor(scrollLeft / this.viewParameters.pixelPerDay);
    return this.viewParameters.dateDisplayStart.clone().add(nonVisibleDaysLeft, 'days');
  }

  getLastDayInViewport() {
    const outerContainer = this.getParentScrollContainer();
    const { scrollLeft } = outerContainer;
    const width = outerContainer.offsetWidth;
    const viewPortRight = scrollLeft + width;
    const daysUntilViewPortEnds = Math.ceil(viewPortRight / this.viewParameters.pixelPerDay) + 1;
    return this.viewParameters.dateDisplayStart.clone().add(daysUntilViewPortEnds, 'days');
  }

  forceCursor(cursor:string) {
    const root = this.workPackageTable?.tableAndTimelineContainer ?? this.element;
    root.querySelectorAll<HTMLElement>(
      `.${timelineElementCssClass}, .wp-timeline-cell, .hascontextmenu, .leftHandle, .rightHandle`,
    ).forEach((element) => { element.style.cursor = cursor; });
  }

  resetCursor() {
    this.forceCursor('');
  }

  private disposeCells():void {
    runCleanup(() => this.cellsRenderer.destroy());
    const groups = Object.values(this.collapsedGroupsCellsMap);
    this.collapsedGroupsCellsMap = {};
    groups.flat().forEach((cell) => runCleanup(() => cell.clear()));
  }

  private disposeSelectionMode():void {
    this._viewParameters.activeSelectionMode = null;
    this._viewParameters.selectionModeStart = null;

    if (this.selectionParams.notification) {
      const notification = this.selectionParams.notification;
      this.selectionParams.notification = null;
      runCleanup(() => this.toastService.remove(notification));
    }

    runCleanup(this.releaseSelectionEscape);
    this.releaseSelectionEscape = () => undefined;

    runCleanup(() => this.element?.classList.remove('active-selection-mode'));
    runCleanup(() => this.element?.querySelectorAll(`.${timelineMarkerSelectionStartClass}`)
      .forEach((element) => element.classList.remove(timelineMarkerSelectionStartClass)));
  }

  private resetSelectionMode() {
    this.disposeSelectionMode();
    if (!this.destroyed) this.refreshView();
  }

  private activateSelectionMode(start:string, callback:(wp:WorkPackageResource) => unknown) {
    const table = this.workPackageTable;
    if (!this.attachedTo(table)) return;
    this.disposeSelectionMode();
    start = start.toString(); // old system bug: ID can be a 'number'

    this._viewParameters.activeSelectionMode = (wp:WorkPackageResource) => {
      if (!this.attachedTo(table)) return;
      callback(wp);
      this.resetSelectionMode();
    };

    this._viewParameters.selectionModeStart = start;
    const escape = (event:KeyboardEvent) => {
      if (event.key === 'Escape' && this.attachedTo(table) && this._viewParameters.activeSelectionMode) {
        event.preventDefault();
        this.resetSelectionMode();
      }
    };
    document.addEventListener('keydown', escape, true);
    this.releaseSelectionEscape = () => document.removeEventListener('keydown', escape, true);
    this.selectionParams.notification = this.toastService.addNotice(this.text.selectionMode);

    this.element.classList.add('active-selection-mode');

    this.refreshView();
  }

  async requireNonWorkingDays(start:Date|string, end:Date|string, table:WorkPackageTable) {
    if (!table || !this.attachedTo(table)) return;
    const days = await firstValueFrom(
      this
        .daysService
        .requireNonWorkingYears$(start, end)
        .pipe(take(1)),
    );
    if (this.attachedTo(table)) this.nonWorkingDays = days;
  }

  isNonWorkingDay(date:Date|string):boolean {
    const formatted = moment(date).format('YYYY-MM-DD');
    return (this.nonWorkingDays.findIndex((el) => el.date === formatted) !== -1);
  }

  private calculateViewParams(currentParams:TimelineViewParameters):boolean {
    if (this.disableViewParamsCalculation) {
      return false;
    }

    const newParams = new TimelineViewParameters();
    let changed = false;
    const workPackagesToCalculateTimelineWidthFrom = this.getWorkPackagesToCalculateTimelineWidthFrom();

    workPackagesToCalculateTimelineWidthFrom.forEach((renderedRow) => {
      const wpId = renderedRow.workPackageId;

      if (!wpId) {
        return;
      }
      const workPackageState:InputState<WorkPackageResource> = this.states.workPackages.get(wpId);
      const workPackage:WorkPackageResource|undefined = workPackageState.value;

      if (!workPackage) {
        return;
      }

      // We may still have a reference to a row that, e.g., just got deleted
      const startDate = workPackage.startDate ? moment(workPackage.startDate) : currentParams.now;
      const dueDate = workPackage.dueDate ? moment(workPackage.dueDate) : currentParams.now;
      const date = workPackage.date ? moment(workPackage.date) : currentParams.now;

      // Also include the baseline comparison dates, so a baseline bar lying before/after
      // the work package's current dates stays within the rendered/scrollable range.
      const baseline = this.wpTableBaseline.isActive() ? workPackage.attributesByTimestamp?.[0] : undefined;
      const baselineStart = baseline?._meta.exists ? (baseline.startDate ?? baseline.date) : undefined;
      const baselineDue = baseline?._meta.exists ? (baseline.dueDate ?? baseline.date) : undefined;
      const baselineStartDate = baselineStart ? moment(baselineStart) : currentParams.now;
      const baselineDueDate = baselineDue ? moment(baselineDue) : currentParams.now;

      // start date
      // Both baseline dates are included here, not just baselineStartDate: a baseline with
      // only a due date (no start) would otherwise only ever widen the end boundary, leaving
      // a finish-only baseline far in the past unreachable by scrolling left.
      newParams.dateDisplayStart = moment.min(
        newParams.dateDisplayStart,
        currentParams.now,
        startDate,
        date,
        baselineStartDate,
        baselineDueDate,
      ).clone(); // clone because currentParams.now should not be changed

      // finish date
      newParams.dateDisplayEnd = moment.max(
        newParams.dateDisplayEnd,
        currentParams.now,
        dueDate,
        date,
        baselineStartDate,
        baselineDueDate,
      ).clone(); // clone because currentParams.now should not be changed
    });

    // left spacing
    newParams.dateDisplayStart.subtract(currentParams.dayCountForMarginLeft, 'days'); // .subtract modifies its instance

    // right spacing
    // RR: kept both variants for documentation purpose.
    // A: calculate the minimal width based on the width of the timeline view
    // B: calculate the minimal width based on the window width
    const width = this.element.children[0]?.clientWidth || document.body.clientWidth; // A with fallback to B

    const { pixelPerDay } = currentParams;
    const visibleDays = Math.ceil((width / pixelPerDay) * 1.5);
    newParams.dateDisplayEnd.add(visibleDays, 'days'); // .add modifies its instance

    // Check if view params changed:

    // start date
    if (!newParams.dateDisplayStart.isSame(this._viewParameters.dateDisplayStart)) {
      changed = true;
      this._viewParameters.dateDisplayStart = newParams.dateDisplayStart;
    }

    // end date
    if (!newParams.dateDisplayEnd.isSame(this._viewParameters.dateDisplayEnd)) {
      changed = true;
      this._viewParameters.dateDisplayEnd = newParams.dateDisplayEnd;
    }

    // Calculate the visible viewport
    const firstDayInViewport = this.getFirstDayInViewport();
    const lastDayInViewport = this.getLastDayInViewport();
    const viewport:[Moment, Moment] = [firstDayInViewport, lastDayInViewport];
    this._viewParameters.visibleViewportAtCalculationTime = viewport;

    return changed;
  }

  private applyAutoZoomLevel() {
    if (this.workPackageIdOrder.length === 0) {
      return;
    }

    const workPackagesToCalculateWidthFrom = this.getWorkPackagesToCalculateTimelineWidthFrom();
    const daysSpan = calculateDaySpan(workPackagesToCalculateWidthFrom, this.states.workPackages, this._viewParameters);
    const timelineWidthInPx = this.element.parentElement?.clientWidth! - (2 * requiredPixelMarginLeft);

    for (const zoomLevel of zoomLevelOrder) {
      const pixelPerDay = getPixelPerDayForZoomLevel(zoomLevel);
      const visibleDays = timelineWidthInPx / pixelPerDay;

      if (visibleDays >= daysSpan || zoomLevel === zoomLevelOrder.at(-1)) {
        // Zoom level is enough
        const previousZoomLevel = this._viewParameters.settings.zoomLevel;

        // did the zoom level changed?
        if (previousZoomLevel !== zoomLevel) {
          this._viewParameters.settings.zoomLevel = zoomLevel;
          this.wpTableComponent.timeline.scrollLeft = 0;
        }

        this.wpTableTimeline.appliedZoomLevel = zoomLevel;
        return;
      }
    }
  }

  setupManageCollapsedGroupHeaderCells() {
    this.workPackageViewCollapsedGroupsService.updates$()
      .pipe(
        this.commonPipes,
      )
      .subscribe((groupsCollapseEvent:IGroupsCollapseEvent) => {
        this.manageCollapsedGroupHeaderCells(
          groupsCollapseEvent,
          this.querySpace.results.value!.elements,
          this.collapsedGroupsCellsMap,
        );
      });
  }

  manageCollapsedGroupHeaderCells(groupsCollapseConfig:IGroupsCollapseEvent,
    tableWorkPackages:WorkPackageResource[],
    collapsedGroupsCellsMap:IGroupCellsMap) {
    const refreshAllGroupHeaderCells = groupsCollapseConfig.allGroupsChanged;
    const collapsedGroupsChange = groupsCollapseConfig.state;
    const collapsedGroupsChangeArray = Object.keys(collapsedGroupsChange);
    let groupsToUpdate:string[] = [];

    if (!collapsedGroupsChangeArray.length) {
      return;
    }

    if (refreshAllGroupHeaderCells) {
      groupsToUpdate = collapsedGroupsChangeArray.filter((groupIdentifier) => this.shouldManageCollapsedGroupHeaderCells(groupIdentifier, groupsCollapseConfig));
    } else {
      const groupIdentifier = groupsCollapseConfig.lastChangedGroup!;
      if (this.shouldManageCollapsedGroupHeaderCells(groupIdentifier, groupsCollapseConfig)) {
        groupsToUpdate = [groupIdentifier];
      }
    }

    groupsToUpdate.forEach((groupIdentifier) => {
      const groupIsCollapsed = collapsedGroupsChange[groupIdentifier];

      if (groupIsCollapsed) {
        this.createCollapsedGroupHeaderCells(groupIdentifier, tableWorkPackages, collapsedGroupsCellsMap);
      } else {
        this.removeCollapsedGroupHeaderCells(groupIdentifier, collapsedGroupsCellsMap);
      }
    });
  }

  shouldManageCollapsedGroupHeaderCells(groupIdentifier:string, groupsCollapseConfig:IGroupsCollapseEvent) {
    const keyGroupType = groupTypeFromIdentifier(groupIdentifier);

    return this.workPackageViewCollapsedGroupsService.groupTypesWithHeaderCellsWhenCollapsed.includes(keyGroupType)
      && this.workPackageViewCollapsedGroupsService.groupTypesWithHeaderCellsWhenCollapsed.includes(groupsCollapseConfig.groupedBy!);
  }

  createCollapsedGroupHeaderCells(groupIdentifier:string, tableWorkPackages:WorkPackageResource[], collapsedGroupsCellsMap:IGroupCellsMap) {
    this.removeCollapsedGroupHeaderCells(groupIdentifier, collapsedGroupsCellsMap);

    const changedGroupId = groupIdFromIdentifier(groupIdentifier);
    const changedGroupType = groupTypeFromIdentifier(groupIdentifier);
    const changedGroupTableWorkPackages = tableWorkPackages.filter((tableWorkPackage) => (tableWorkPackage[changedGroupType] as HalResource).id === changedGroupId);
    const changedGroupWpsWithHeaderCells = changedGroupTableWorkPackages.filter((tableWorkPackage) => this.shouldBeShownInCollapsedGroupHeaders(tableWorkPackage)
      && (tableWorkPackage.date || tableWorkPackage.startDate));
    const changedGroupWpsWithHeaderCellsIds = changedGroupWpsWithHeaderCells.map((workPackage) => workPackage.id!);

    this.collapsedGroupsCellsMap[groupIdentifier] = this.cellsRenderer.buildCellsAndRenderOnRow(changedGroupWpsWithHeaderCellsIds, `group-${groupIdentifier}-timeline`, true);
  }

  removeCollapsedGroupHeaderCells(groupIdentifier:string, collapsedGroupsCellsMap:IGroupCellsMap) {
    if (collapsedGroupsCellsMap[groupIdentifier]) {
      collapsedGroupsCellsMap[groupIdentifier].forEach((cell:WorkPackageTimelineCell) => cell.clear());
      collapsedGroupsCellsMap[groupIdentifier] = [];
    }
  }

  refreshCollapsedGroupsHeaderCells(collapsedGroupsCellsMap:IGroupCellsMap, cellsRenderer:WorkPackageTimelineCellsRenderer) {
    Object.keys(collapsedGroupsCellsMap).forEach((collapsedGroupKey) => {
      const collapsedGroupCells = collapsedGroupsCellsMap[collapsedGroupKey];

      collapsedGroupCells.forEach((cell) => cellsRenderer.refreshSingleCell(cell, false, true));
    });
  }

  shouldBeShownInCollapsedGroupHeaders(workPackage:WorkPackageResource) {
    return this.workPackageViewCollapsedGroupsService
      .wpTypesToShowInCollapsedGroupHeaders
      .some((wpTypeFunction) => wpTypeFunction(workPackage));
  }

  getWorkPackagesToCalculateTimelineWidthFrom() {
    // Include work packages that are show in collapsed group
    // headers into the calculation, if not they could be rendered out
    // of the timeline (ie: milestones are shown on collapsed row groups).
    return [...this.workPackageIdOrder, ...this.workPackagesWithGroupHeaderCell];
  }
}
