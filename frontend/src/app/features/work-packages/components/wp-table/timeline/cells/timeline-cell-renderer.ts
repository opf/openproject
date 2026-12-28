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

import moment, { Moment } from 'moment';
import { WorkPackageResource } from 'core-app/features/hal/resources/work-package-resource';
import { DisplayFieldRenderer } from 'core-app/shared/components/fields/display/display-field-renderer';
import { Injector } from '@angular/core';
import { Highlighting } from 'core-app/features/work-packages/components/wp-fast-table/builders/highlighting/highlighting.functions';
import { HierarchyRenderPass } from 'core-app/features/work-packages/components/wp-fast-table/builders/modes/hierarchy/hierarchy-render-pass';
import { WorkPackageViewTimelineService } from 'core-app/features/work-packages/routing/wp-view-base/view-services/wp-view-timeline.service';
import { WorkPackageViewBaselineService } from 'core-app/features/work-packages/routing/wp-view-base/view-services/wp-view-baseline.service';
import { WorkPackageChangeset } from 'core-app/features/work-packages/components/wp-edit/work-package-changeset';
import { lazyInject } from 'core-app/shared/helpers/angular/lazy-inject';
import { getCSSVariable } from 'core-app/shared/helpers/dom-helpers';
import { withTooltip } from 'core-app/shared/helpers/tooltip-helper';
import { SchemaCacheService } from 'core-app/core/schemas/schema-cache.service';
import { I18nService } from 'core-app/core/i18n/i18n.service';
import { WeekdayService } from 'core-app/core/days/weekday.service';
import { TimezoneService } from 'core-app/core/datetime/timezone.service';
import { WorkPackageTimelineTableController } from '../container/wp-timeline-container.directive';
import { WorkPackageCellLabels } from './wp-timeline-cell-labels';
import {
  calculatePositionValueForDayCount,
  calculatePositionValueForDayCountingPx,
  RenderInfo,
  timelineBackgroundElementClass,
  timelineElementCssClass,
  timelineMarkerSelectionStartClass,
} from '../wp-timeline';
import { IOPFieldSchema } from 'core-app/features/hal/interfaces';

export interface CellDateMovement {
  // Target values to move work package to
  startDate?:Moment;
  dueDate?:Moment;
  // Target value to move milestone to
  date?:Moment;
}

export type LabelPosition = 'left'|'right'|'farRight';
export type MouseDirection = 'left'|'right'|'both'|'create'|'dragright';

export const classNameLeftLabel = 'labelLeft';
export const classNameRightContainer = 'containerRight';
export const classNameRightLabel = 'labelRight';
export const classNameLeftHoverLabel = 'labelHoverLeft';
export const classNameRightHoverLabel = 'labelHoverRight';
export const classNameHoverStyle = '-label-style';
export const classNameFarRightLabel = 'labelFarRight';
export const classNameShowOnHover = 'show-on-hover';
export const classNameHideOnHover = 'hide-on-hover';
export const classNameLeftHandle = 'leftHandle';
export const classNameRightHandle = 'rightHandle';

export class TimelineCellRenderer {
  readonly wpTableTimeline = lazyInject(WorkPackageViewTimelineService, { injector: () => this.injector });

  readonly wpTableBaseline = lazyInject(WorkPackageViewBaselineService, { injector: () => this.injector });

  readonly weekdayService = lazyInject(WeekdayService, { injector: () => this.injector });

  readonly schemaCache = lazyInject(SchemaCacheService, { injector: () => this.injector });

  readonly I18n = lazyInject(I18nService, { injector: () => this.injector });

  readonly timezoneService = lazyInject(TimezoneService, { injector: () => this.injector });

  public text = {
    label_children_derived_duration: this.I18n().t('js.label_children_derived_duration'),
  };

  public ganttChartRowHeight:number;

  public mouseDirection:MouseDirection;

  public fieldRenderer:DisplayFieldRenderer = new DisplayFieldRenderer(this.injector, 'timeline');

  protected mouseDownCursorType:string;

  constructor(readonly injector:Injector,
    readonly workPackageTimeline:WorkPackageTimelineTableController) {
    this.ganttChartRowHeight = +getCSSVariable('--table-timeline--row-height').replace('px', '');
  }

  public readonly type:string = 'bar';

  public canMoveDates(wp:WorkPackageResource):boolean {
    const schema = this.schemaCache().of(wp);
    return (schema.startDate as IOPFieldSchema).writable && (schema.dueDate as IOPFieldSchema).writable && schema.isAttributeEditable('startDate');
  }

  public isEmpty(wp:WorkPackageResource) {
    const start = moment(wp.startDate);
    const due = moment(wp.dueDate);
    const noStartAndDueValues = Number.isNaN(start.valueOf()) && Number.isNaN(due.valueOf());
    return noStartAndDueValues;
  }

  /**
   * The API only includes a date in `attributesByTimestamp` when it actually changed since
   * the baseline; an absent key means the date is unchanged, so it falls back to the current
   * value. An explicit `null` means the work package genuinely had no date at the baseline.
   */
  public getBaselineDates(renderInfo:RenderInfo):{ start:Moment, due:Moment }|null {
    const { workPackage } = renderInfo;
    const baseline = workPackage.attributesByTimestamp?.[0];
    if (!baseline?._meta.exists) {
      return null;
    }

    const hasStartDateKey = Object.prototype.hasOwnProperty.call(baseline, 'startDate');
    const hasDueDateKey = Object.prototype.hasOwnProperty.call(baseline, 'dueDate');
    const startDate = hasStartDateKey ? baseline.startDate : workPackage.startDate;
    const dueDate = hasDueDateKey ? baseline.dueDate : workPackage.dueDate;
    let start = moment(startDate);
    let due = moment(dueDate);

    // The work package may have been a milestone (a single `date`, no start/due) at the
    // baseline. A milestone snapshot never carries startDate/dueDate keys at all, so check for their absence
    // directly - otherwise a WP with valid current dates would silently keep
    // showing those instead of the historical milestone date.
    if (!hasStartDateKey && !hasDueDateKey && Object.prototype.hasOwnProperty.call(baseline, 'date')) {
      start = moment(baseline.date);
      due = start;
    }

    // Neither date is set, at the baseline nor now - there is nothing meaningful to draw.
    if (Number.isNaN(start.valueOf()) && Number.isNaN(due.valueOf())) {
      return null;
    }

    return { start, due };
  }

  public displayPlaceholderUnderCursor(ev:MouseEvent, renderInfo:RenderInfo):HTMLElement {
    const [dateUnderCursor, dayOffset] = this.cursorDateAndDayOffset(ev, renderInfo);
    const duration = this.displayDurationForDate(renderInfo, dateUnderCursor);
    const width = duration * renderInfo.viewParams.pixelPerDay || 30;

    const placeholder = document.createElement('div');
    placeholder.style.pointerEvents = 'none';
    placeholder.style.position = 'absolute';
    placeholder.style.height = '1em';
    placeholder.style.width = `${width}px`;
    placeholder.style.zIndex = '9999';
    placeholder.style.left = `${dayOffset * renderInfo.viewParams.pixelPerDay}px`;
    this.applyTypeColor(renderInfo, placeholder);

    return placeholder;
  }

  /**
   * Assign changed dates to the work package.
   * For generic work packages, assigns start and finish date.
   *
   */
  public assignDateValues(
    change:WorkPackageChangeset,
    labels:WorkPackageCellLabels,
    dates:CellDateMovement,
  ):void {
    this.assignDate(change, 'startDate', dates.startDate!);
    this.assignDate(change, 'dueDate', dates.dueDate!);

    this.updateLabels(true, labels, change);
  }

  /**
   * Handle movement by <delta> days of the work package to either (or both) edge(s)
   * depending on which initial date was set.
   */
  public onDaysMoved(change:WorkPackageChangeset,
    dayUnderCursor:Moment,
    delta:number,
    direction:MouseDirection):CellDateMovement {
    const initialStartDate = change.pristineResource.startDate;
    const initialDueDate = change.pristineResource.dueDate;

    const now = moment().format('YYYY-MM-DD');

    const startDate = moment(change.projectedResource.startDate);
    const dueDate = moment(change.projectedResource.dueDate);

    const dates:CellDateMovement = {};

    if (direction === 'left') {
      dates.startDate = moment(initialStartDate || initialDueDate).add(delta, 'days');
    } else if (direction === 'right') {
      // When no due date is present and the start date is in the past,
      // we assume the task hasn't finished yet, meaning the end date is not in the past.
      // To cover this case we have to choose the start date, only when it's in the future,
      // and choose now if the start date is in the past.
      const calculatedDueDate = initialDueDate || (now > initialStartDate ? now : initialStartDate);
      dates.dueDate = moment(calculatedDueDate).add(delta, 'days');
    } else if (direction === 'both') {
      if (initialStartDate) {
        dates.startDate = moment(initialStartDate).add(delta, 'days');
      }
      if (initialDueDate) {
        dates.dueDate = moment(initialDueDate).add(delta, 'days');
      }
    } else if (direction === 'dragright') {
      dates.dueDate = startDate.clone().add(delta, 'days');
    }

    // avoid negative "overdrag" if only start or due are changed
    if (direction !== 'both') {
      if (dates.startDate?.isAfter(dueDate)) {
        dates.startDate = dueDate;
      } else if (dates.dueDate?.isBefore(startDate)) {
        dates.dueDate = startDate;
      }
    }

    return dates;
  }

  public onMouseDown(ev:MouseEvent,
    dateForCreate:string|null,
    renderInfo:RenderInfo,
    labels:WorkPackageCellLabels):MouseDirection {
    // check for active selection mode
    if (renderInfo.viewParams.activeSelectionMode) {
      renderInfo.viewParams.activeSelectionMode(renderInfo.workPackage);
      ev.preventDefault();
      this.mouseDirection = 'both';
      return 'both'; // irrelevant
    }

    const projection = renderInfo.change.projectedResource;
    let direction:Exclude<MouseDirection, 'create'>;

    const target = ev.target as HTMLElement;

    // Update the cursor and maybe set start/due values
    if (target.classList.contains(classNameLeftHandle)) {
      // only left
      direction = 'left';
      this.mouseDirection = 'left';
      this.mouseDownCursorType = 'col-resize';
      projection.startDate ??= projection.dueDate;
    } else if (target.classList.contains(classNameRightHandle) || dateForCreate) {
      // only right
      direction = 'right';
      this.mouseDirection = 'right';
      this.mouseDownCursorType = 'col-resize';
    } else {
      // both
      direction = 'both';
      this.mouseDirection = 'both';
      this.mouseDownCursorType = 'ew-resize';
    }

    this.workPackageTimeline.forceCursor(this.mouseDownCursorType);

    if (dateForCreate) {
      const dateUnderCursor = this.cursorDateAndDayOffset(ev, renderInfo)[0];
      const duration = this.displayDurationForDate(renderInfo, dateUnderCursor) - 1;

      projection.startDate = dateForCreate;
      projection.dueDate = moment(dateForCreate).add(duration, 'days').format('YYYY-MM-DD');
      direction = 'dragright';
      this.mouseDirection = 'dragright';
    }

    this.updateLabels(true, labels, renderInfo.change);

    return direction;
  }

  public onMouseDownEnd(labels:WorkPackageCellLabels, change:WorkPackageChangeset) {
    // Reset the cursor set by onMouseDown
    this.mouseDownCursorType = '';
    this.workPackageTimeline.forceCursor(this.mouseDownCursorType);
    this.updateLabels(false, labels, change);
  }

  /**
   * @return true, if the element should still be displayed.
   *         false, if the element must be removed from the timeline.
   */
  public update(element:HTMLDivElement, labels:WorkPackageCellLabels|null, renderInfo:RenderInfo):boolean {
    const { change } = renderInfo;
    const bar = element.querySelector<HTMLElement>(`.${timelineBackgroundElementClass}`);
    if (!bar) { return false; }

    let start = moment(change.projectedResource.startDate);
    let due = moment(change.projectedResource.dueDate);
    const rawStart = start.clone();
    const rawDue = due.clone();

    if (Number.isNaN(start.valueOf()) && Number.isNaN(due.valueOf())) {
      element.style.visibility = 'hidden';
    } else {
      element.style.visibility = 'visible';
    }

    // only start date, fade out bar to the right
    if (Number.isNaN(due.valueOf()) && !Number.isNaN(start.valueOf())) {
      // Set due date to today
      due = moment();
      bar.setAttribute('style', 'background-image: linear-gradient(90deg, rgba(255,255,255,0) 0%, var(--body-background) 100%) !important');
    }

    // only finish date, fade out bar to the left
    if (Number.isNaN(start.valueOf()) && !Number.isNaN(due.valueOf())) {
      start = due.clone();
      bar.setAttribute('style', 'background-image: linear-gradient(90deg, var(--body-background) 0%, rgba(255,255,255,0) 80%) !important');
    }

    this.setElementPositionAndSize(element, renderInfo, start, due);

    // Update labels if any
    if (labels) {
      this.updateLabels(false, labels, change);
    }

    this.checkForActiveSelectionMode(renderInfo, bar);
    this.checkForSpecialDisplaySituations(renderInfo, bar);
    this.applyTypeColor(renderInfo, bar);
    this.renderBaselineBar(renderInfo, element, start, due, rawStart, rawDue);

    return true;
  }

  public cursorDateAndDayOffset(ev:MouseEvent, renderInfo:RenderInfo):[Moment, number] {
    const dayOffset = Math.floor(ev.offsetX / renderInfo.viewParams.pixelPerDay);
    const dateUnderCursor = renderInfo.viewParams.dateDisplayStart.clone().add(dayOffset, 'days');
    return [dateUnderCursor, dayOffset];
  }

  protected checkForActiveSelectionMode(renderInfo:RenderInfo, element:HTMLElement) {
    if (renderInfo.viewParams.activeSelectionMode) {
      element.style.backgroundImage = ''; // required! unable to disable "fade out bar" with css

      if (renderInfo.viewParams.selectionModeStart === `${renderInfo.workPackage.id!}`) {
        element.classList.add(timelineMarkerSelectionStartClass);
        element.style.background = 'none';
      }
    }
  }

  /**
   * Takes the date under the cursor and the work package's duration.
   * It calculates the adjusted duration based on the number of NonWorkingDays
   * that fall in the range of the ( date .. date + duration ).
   * @param renderInfo
   * @param date where we start the duration calculation from
   * @return {number} the NonWorkingDays adjusted duration
   */

  protected displayDurationForDate(renderInfo:RenderInfo, date:Moment):number {
    const { workPackage } = renderInfo;
    let duration = Number(moment.duration(workPackage.duration ?? 'P1D').asDays().toFixed(0));

    if (workPackage.ignoreNonWorkingDays) {
      return duration;
    }

    const { dateDisplayEnd } = renderInfo.viewParams;
    let newDuration = 0;

    for (newDuration; newDuration < duration; newDuration++) {
      const currentDate = date.clone().add(newDuration, 'days');

      // Stop adding duration when we reach end of the visible table
      if (currentDate > dateDisplayEnd) {
        break;
      }
      // Extend the duration if the currentDate is non-working
      if (this.weekdayService().isNonWorkingDay(currentDate.toDate() || this.workPackageTimeline.isNonWorkingDay(currentDate.toDate()))) {
        duration += 1;
      }
    }
    return newDuration;
  }

  getMarginLeftOfLeftSide(renderInfo:RenderInfo):number {
    const projection = renderInfo.change.projectedResource;

    let start = moment(projection.startDate);
    const due = moment(projection.dueDate);
    start = Number.isNaN(start.valueOf()) ? due.clone() : start;

    const offsetStart = start.diff(renderInfo.viewParams.dateDisplayStart, 'days');

    return calculatePositionValueForDayCountingPx(renderInfo.viewParams, offsetStart);
  }

  getMarginLeftOfRightSide(renderInfo:RenderInfo):number {
    const projection = renderInfo.change.projectedResource;

    let start = moment(projection.startDate);
    let due = moment(projection.dueDate);

    start = Number.isNaN(start.valueOf()) ? due.clone() : start;
    due = Number.isNaN(due.valueOf()) ? start.clone() : due;

    const offsetStart = start.diff(renderInfo.viewParams.dateDisplayStart, 'days');
    const duration = due.diff(start, 'days') + 1;

    return calculatePositionValueForDayCountingPx(renderInfo.viewParams, offsetStart + duration);
  }

  getPaddingLeftForIncomingRelationLines(renderInfo:RenderInfo):number {
    return renderInfo.viewParams.pixelPerDay / 8;
  }

  getPaddingRightForOutgoingRelationLines(_renderInfo:RenderInfo):number {
    return 0;
  }

  /**
   * Render the generic cell element, a bar spanning from
   * start to finish date.
   */
  public render(_renderInfo:RenderInfo):HTMLDivElement {
    const container = document.createElement('div');
    const bar = document.createElement('div');
    const left = document.createElement('div');
    const right = document.createElement('div');

    container.className = `${timelineElementCssClass} ${this.type}`;
    bar.className = timelineBackgroundElementClass;
    left.className = classNameLeftHandle;
    right.className = classNameRightHandle;
    container.appendChild(bar);
    container.appendChild(left);
    container.appendChild(right);

    return container;
  }

  createAndAddLabels(renderInfo:RenderInfo, element:HTMLElement):WorkPackageCellLabels {
    // create left label
    const labelLeft = document.createElement('div');
    labelLeft.classList.add(classNameLeftLabel, classNameHideOnHover);
    element.appendChild(labelLeft);

    // create right container
    const containerRight = document.createElement('div');
    containerRight.classList.add(classNameRightContainer);
    element.appendChild(containerRight);

    // create right label
    const labelRight = document.createElement('div');
    labelRight.classList.add(classNameRightLabel, classNameHideOnHover);
    containerRight.appendChild(labelRight);

    // create far right label
    const labelFarRight = document.createElement('div');
    labelFarRight.classList.add(classNameFarRightLabel, classNameHideOnHover);
    containerRight.appendChild(labelFarRight);

    // create left hover label
    const labelHoverLeft = document.createElement('div');
    labelHoverLeft.classList.add(classNameLeftHoverLabel, classNameShowOnHover, classNameHoverStyle);
    element.appendChild(labelHoverLeft);

    // create right hover label
    const labelHoverRight = document.createElement('div');
    labelHoverRight.classList.add(classNameRightHoverLabel, classNameShowOnHover, classNameHoverStyle);
    element.appendChild(labelHoverRight);

    const labels = new WorkPackageCellLabels(labelLeft, labelHoverLeft, labelRight, labelHoverRight, labelFarRight);
    this.updateLabels(false, labels, renderInfo.change);

    return labels;
  }

  protected applyTypeColor(renderInfo:RenderInfo, bg:HTMLElement):void {
    const wp = renderInfo.workPackage;
    const { type } = wp;
    const selectionMode = renderInfo.viewParams.activeSelectionMode;

    // Don't apply the class in selection mode
    const { id } = type;
    const highlightClasses = Highlighting.backgroundClass('type', id!).split(' ');
    if (selectionMode) {
      bg.classList.remove(...highlightClasses);
    } else {
      bg.classList.add(...highlightClasses);
    }
  }

  protected assignDate(change:WorkPackageChangeset, attributeName:string, value:Moment) {
    if (value) {
      change.projectedResource[attributeName] = value.format('YYYY-MM-DD');
    }
  }

  setElementPositionAndSize(element:HTMLElement, renderInfo:RenderInfo, start:Moment, due:Moment) {
    const { viewParams } = renderInfo;
    // offset left
    const offsetStart = start.diff(viewParams.dateDisplayStart, 'days');
    element.style.left = calculatePositionValueForDayCount(viewParams, offsetStart);

    // duration
    const duration = due.diff(start, 'days') + 1;
    element.style.width = calculatePositionValueForDayCount(viewParams, duration);

    // ensure minimum width
    if (!Number.isNaN(start.valueOf()) || !Number.isNaN(due.valueOf())) {
      const minWidth = Math.max(renderInfo.viewParams.pixelPerDay, 2);
      element.style.minWidth = `${minWidth}px`;
    }
  }

  /**
   * Position the baseline marker. For a generic bar, this spans the full start/due range
   * like {@link setElementPositionAndSize}; the milestone renderer overrides this to place
   * a single, fixed-size marker instead.
   */
  protected positionBaselineElement(element:HTMLElement, renderInfo:RenderInfo, start:Moment, due:Moment) {
    this.setElementPositionAndSize(element, renderInfo, start, due);
  }

  /**
   * The tooltip shown while hovering the baseline marker, stating the dates it represents.
   */
  protected baselineTooltip(start:Moment, due:Moment):string {
    return this.I18n().t('js.work_packages.baseline.previous_dates_tooltip', {
      start_date: this.formattedBaselineDate(start),
      finish_date: this.formattedBaselineDate(due),
    });
  }

  protected formattedBaselineDate(date:Moment):string {
    return date.isValid() ? date.format(this.timezoneService().getDateFormat()) : '';
  }

  /**
   * `withTooltip` appends a `<tool-tip>` element as a sibling of the control, referencing it
   * by id; removing just the control would leave that tooltip orphaned in the row.
   */
  protected removeBaselineTooltip(control:HTMLElement) {
    if (control.id) {
      control.ownerDocument.querySelector(`tool-tip[for="${CSS.escape(control.id)}"]`)?.remove();
    }
  }

  cursorOrDatesAreNonWorking(evOrDates:MouseEvent|Moment[], renderInfo:RenderInfo, direction?:MouseDirection|null):boolean {
    if (renderInfo.workPackage.ignoreNonWorkingDays) {
      return false;
    }

    const dates = (evOrDates instanceof MouseEvent)
      ? [this.cursorDateAndDayOffset(evOrDates, renderInfo)[0]]
      : evOrDates;
    if (!renderInfo.workPackage.ignoreNonWorkingDays && direction === 'both'
      && (this.weekdayService().isNonWorkingDay(dates[dates.length - 1].toDate() || this.workPackageTimeline.isNonWorkingDay(dates[dates.length - 1].toDate())))) {
      return false;
    }
    return dates.some((date) => (this.weekdayService().isNonWorkingDay(date.toDate()) || this.workPackageTimeline.isNonWorkingDay(date.toDate())));
  }

  /**
   * Changes the presentation of the work package.
   *
   * Known cases:
   * 1. Display a clamp if this work package is a parent element
   *    and display a box wrapping all the visible children when the
   *    parent is hovered
   */
  checkForSpecialDisplaySituations(renderInfo:RenderInfo, bar:HTMLElement) {
    const wp = renderInfo.workPackage;
    const row = bar.parentElement!.parentElement!;
    const selectionMode = renderInfo.viewParams.activeSelectionMode;

    // Cannot edit the work package if it has children
    // and it is not on 'Manual scheduling' mode
    if (!wp.isLeaf && !selectionMode && !wp.scheduleManually) {
      bar.classList.add('-readonly');
    } else {
      bar.classList.remove('-readonly');
    }

    // Display the children's duration clamp
    if (wp.derivedStartDate && wp.derivedDueDate) {
      const derivedStartDate = moment(wp.derivedStartDate);
      const derivedDueDate = moment(wp.derivedDueDate);
      const startDate = moment(renderInfo.change.projectedResource.startDate);
      const dueDate = moment(renderInfo.change.projectedResource.dueDate);
      const previousChildrenDurationBar = row.querySelector('.children-duration-bar');
      const childrenDurationBar = document.createElement('div');
      const childrenDurationHoverContainer = document.createElement('div');
      const visibleChildren = this.workPackageTimeline.timelineBody.querySelectorAll(`.wp-timeline-cell.__hierarchy-group-${wp.id}:not([class*='__collapsed-group'])`).length || 0;

      childrenDurationBar.classList.add('children-duration-bar', '-clamp-style');
      childrenDurationBar.title = this.text.label_children_derived_duration;
      childrenDurationHoverContainer.classList.add('children-duration-hover-container');
      childrenDurationHoverContainer.style.height = `${this.ganttChartRowHeight * visibleChildren + 10}px`;

      if (derivedStartDate.isBefore(startDate) || derivedDueDate.isAfter(dueDate)) {
        childrenDurationBar.classList.add('-duration-overflow');
      }

      this.setElementPositionAndSize(childrenDurationBar, renderInfo, derivedStartDate, derivedDueDate);

      if (previousChildrenDurationBar) {
        previousChildrenDurationBar.remove();
      }

      childrenDurationBar.appendChild(childrenDurationHoverContainer);
      row.appendChild(childrenDurationBar);
    }

    // Check for non-working days and display a not-allowed cursor
    // when the startDate, dueDate are non-working days
    const { startDate, dueDate } = renderInfo.change.projectedResource;
    const invalidDates = this.cursorOrDatesAreNonWorking([moment(startDate), moment(dueDate)], renderInfo, this.mouseDirection);

    if (invalidDates) {
      this.workPackageTimeline.forceCursor('not-allowed');
    } else {
      // Restore the previous cursor set by onMouseDown
      this.workPackageTimeline.forceCursor(this.mouseDownCursorType);
    }
  }

  /**
   * Draw a gray bar beneath the work package's bar showing where it was at the
   * baseline comparison timestamp, when the baseline filter is active. If the
   * baseline bar does not overlap with the current bar, a dotted line is drawn
   * connecting the two, bridging whichever gap lies between them.
   */
  protected renderBaselineBar(
    renderInfo:RenderInfo,
    element:HTMLElement,
    currentStart:Moment,
    currentDue:Moment,
    rawCurrentStart:Moment,
    rawCurrentDue:Moment,
  ) {
    const row = element.parentElement!;
    // Grouped rows (e.g. milestones grouped by project) can hold more than one work
    // package's bar/marker, so an unscoped `.baseline-bar` lookup here would find and
    // clobber a sibling work package's element instead of this renderer's own.
    const owner = `[data-work-package-id="${CSS.escape(renderInfo.workPackage.id!)}"]`;
    const dates = this.wpTableBaseline().isActive() ? this.getBaselineDates(renderInfo) : null;

    // Nothing changed since the baseline - a bar identical to the current one would just be
    // visual noise, so skip it the same way as when there is no baseline data at all. Compared
    // against the raw current dates, not currentStart/currentDue - those may already carry a
    // display fallback (e.g. today, for a start-only bar's fade-out), which would never compare
    // equal to a missing baseline date and defeat this check for exactly those cases. moment's
    // isSame() is false for two invalid dates, so "both missing" is checked explicitly.
    const unchanged = (a:Moment, b:Moment) => (Number.isNaN(a.valueOf()) && Number.isNaN(b.valueOf())) || a.isSame(b, 'day');
    if (!dates || (unchanged(dates.start, rawCurrentStart) && unchanged(dates.due, rawCurrentDue))) {
      // Skip the cleanup lookup for the common case (baseline never active for this row);
      // the flag is only set once a baseline bar has actually been attached for this element.
      if (element.dataset.baselineSignature) {
        this.clearBaselineBar(row, owner);
        delete element.dataset.baselineSignature;
      }
      return;
    }

    let { start, due } = dates;
    let gradientStyle:string|null = null;

    // Only a start date, fade the bar out to the right, same as the current bar.
    if (Number.isNaN(due.valueOf()) && !Number.isNaN(start.valueOf())) {
      due = moment();
      gradientStyle = 'background-image: linear-gradient(90deg, rgba(255,255,255,0) 0%, var(--body-background) 100%) !important';
    }

    // Only a due date, fade the bar out to the left, same as the current bar.
    if (Number.isNaN(start.valueOf()) && !Number.isNaN(due.valueOf())) {
      start = due.clone();
      gradientStyle = 'background-image: linear-gradient(90deg, var(--body-background) 0%, rgba(255,255,255,0) 80%) !important';
    }

    // Rebuilding the bar also tears down and recreates the tooltip's `<tool-tip>` custom
    // element, so skip it entirely when nothing that affects shape, gradient, tooltip text
    // or connector placement has changed since the last render — only its pixel position
    // (which also depends on the current zoom level) still needs refreshing every time. The
    // signature lives on this work package's own element, not the row, since a grouped row
    // can hold more than one work package's bar.
    const signature = `${dates.start.valueOf()}|${dates.due.valueOf()}|${rawCurrentStart.valueOf()}|${rawCurrentDue.valueOf()}`;
    let baselineBar = element.dataset.baselineSignature ? row.querySelector<HTMLElement>(`.baseline-bar${owner}`) : null;

    if (!baselineBar || element.dataset.baselineSignature !== signature) {
      if (element.dataset.baselineSignature) {
        this.clearBaselineBar(row, owner);
      }

      baselineBar = document.createElement('div');
      baselineBar.classList.add('baseline-bar');
      baselineBar.dataset.workPackageId = renderInfo.workPackage.id!;
      if (this.type === 'milestone') {
        baselineBar.classList.add('milestone');
      }
      if (gradientStyle) {
        baselineBar.setAttribute('style', gradientStyle);
      }

      row.insertBefore(withTooltip(baselineBar, this.baselineTooltip(dates.start, dates.due), 'description'), element);
      element.dataset.baselineSignature = signature;
    }

    this.positionBaselineElement(baselineBar, renderInfo, start, due);

    // The connector's pixel position depends on the current zoom level, not just
    // the dates, so unlike the bar/tooltip above it must be (re)positioned on
    // every render pass, regardless of whether the signature changed.
    if (due.isBefore(currentStart, 'day')) {
      // Baseline lies fully in the past, connect its end to the current bar's start
      this.renderBaselineConnector(renderInfo, row, due, currentStart, owner);
    } else if (currentDue.isBefore(start, 'day')) {
      // Baseline lies fully in the future, connect the current bar's end to its start
      this.renderBaselineConnector(renderInfo, row, currentDue, start, owner);
    } else {
      row.querySelector(`.baseline-connector${owner}`)?.remove();
    }
  }

  /**
   * Remove a baseline bar (and its tooltip) and connector previously attached to this row for
   * this specific work package, if any - scoped since a grouped row can hold more than one.
   */
  protected clearBaselineBar(row:HTMLElement, owner:string) {
    const previousBaselineBar = row.querySelector<HTMLElement>(`.baseline-bar${owner}`);
    if (previousBaselineBar) {
      this.removeBaselineTooltip(previousBaselineBar);
      previousBaselineBar.remove();
    }
    row.querySelector(`.baseline-connector${owner}`)?.remove();
  }

  /**
   * Draw a dotted line bridging the gap between the end of one bar (`from`) and
   * the start of another (`to`), used when the baseline bar and the current bar
   * do not overlap.
   */
  protected renderBaselineConnector(renderInfo:RenderInfo, row:HTMLElement, from:Moment, to:Moment, owner:string) {
    const { viewParams } = renderInfo;
    const left = calculatePositionValueForDayCountingPx(viewParams, from.clone().add(1, 'day').diff(viewParams.dateDisplayStart, 'days'));
    const right = calculatePositionValueForDayCountingPx(viewParams, to.diff(viewParams.dateDisplayStart, 'days'));

    if (right <= left) {
      row.querySelector(`.baseline-connector${owner}`)?.remove();
      return;
    }

    let connector = row.querySelector<HTMLElement>(`.baseline-connector${owner}`);
    if (!connector) {
      connector = document.createElement('div');
      connector.classList.add('baseline-connector');
      if (this.type === 'milestone') {
        connector.classList.add('milestone');
      }

      connector.dataset.workPackageId = renderInfo.workPackage.id!;
      row.appendChild(connector);
    }

    connector.style.left = `${left}px`;
    connector.style.width = `${right - left}px`;
  }

  protected updateLabels(activeDragNDrop:boolean,
    labels:WorkPackageCellLabels,
    change:WorkPackageChangeset) {
    const labelConfiguration = this.wpTableTimeline().getNormalizedLabels(change.projectedResource);

    if (!activeDragNDrop) {
      // normal display
      this.renderLabel(change, labels, 'left', labelConfiguration.left);
      this.renderLabel(change, labels, 'right', labelConfiguration.right);
      this.renderLabel(change, labels, 'farRight', labelConfiguration.farRight);
    }

    // Update hover labels
    this.renderHoverLabels(labels, change);
  }

  protected renderHoverLabels(labels:WorkPackageCellLabels, change:WorkPackageChangeset) {
    this.renderLabel(change, labels, 'leftHover', 'startDate');
    this.renderLabel(change, labels, 'rightHover', 'dueDate');
  }

  protected renderLabel(change:WorkPackageChangeset,
    labels:WorkPackageCellLabels,
    position:LabelPosition|'leftHover'|'rightHover',
    attribute:string|null) {
    // Get the label position
    // Skip label if it does not exist (milestones)
    const label = labels[position];
    if (!label) {
      return;
    }

    // Reset label value
    label.innerHTML = '';

    if (attribute === null) {
      label.classList.remove('not-empty');
      return;
    }

    // Get the rendered field
    const [field, span] = this.fieldRenderer.renderFieldValue(change.projectedResource, attribute, change);

    if (label && field && span) {
      span.classList.add('label-content');
      label.appendChild(span);
      label.classList.add('not-empty');
    } else if (label) {
      label.classList.remove('not-empty');
    }
  }

  protected isParentWithVisibleChildren(wp:WorkPackageResource):boolean {
    if (!this.workPackageTimeline.inHierarchyMode) {
      return false;
    }

    const renderPass = this.workPackageTimeline.workPackageTable.lastRenderPass as HierarchyRenderPass|null;
    if (renderPass) {
      return !!renderPass.parentsWithVisibleChildren[wp.id!];
    }

    return false;
  }
}
