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

import { ChangeDetectionStrategy, Component, OnChanges, SimpleChanges, input, signal } from '@angular/core';
import type { ChartOptions } from 'chart.js';
import type {
  WorkPackageEmbeddedGraphDataset,
} from 'core-app/shared/components/work-package-graphs/embedded/wp-embedded-graph.component';
import {
  WorkPackageEmbeddedGraphComponent,
} from 'core-app/shared/components/work-package-graphs/embedded/wp-embedded-graph.component';
import { BurndownChartComponent } from 'core-app/features/backlogs/burndown-chart.component';
import { BurnupChartComponent } from 'core-app/features/backlogs/burnup-chart.component';
import { CreatedResolvedComponent } from 'core-app/features/backlogs/created-resolved-chart.component';
import { VelocityChartComponent } from 'core-app/features/backlogs/velocity-chart.component';
import { SprintWorkPackageGraphComponent } from 'core-app/features/backlogs/sprint-work-package-graph.component';
import { BudgetByCostTypeComponent } from 'core-app/shared/components/budget-graphs/overview/budget-by-cost-type.component';
import { ActualCostsComponent } from 'core-app/shared/components/budget-graphs/overview/actual-costs.component';
import { ProjectTimelineGraphComponent } from 'core-app/shared/components/project-timeline-graph/project-timeline-graph.component';

const HOST_STYLES = ':host\n  display: block';

@Component({
  selector: 'op-deferred-burndown-chart',
  imports: [BurndownChartComponent],
  styles: HOST_STYLES,
  template: '@defer (on idle) { <op-burndown-chart [chartData]="chartData()" /> } @placeholder { <div class="op-deferred-element--placeholder"></div> }',
  changeDetection: ChangeDetectionStrategy.OnPush,
})
export class DeferredBurndownChartComponent {
  readonly chartData = input.required<string>();
}

@Component({
  selector: 'op-deferred-burnup-chart',
  imports: [BurnupChartComponent],
  styles: HOST_STYLES,
  template: '@defer (on idle) { <op-burnup-chart [chartData]="chartData()" /> } @placeholder { <div class="op-deferred-element--placeholder"></div> }',
  changeDetection: ChangeDetectionStrategy.OnPush,
})
export class DeferredBurnupChartComponent {
  readonly chartData = input.required<string>();
}

@Component({
  selector: 'op-deferred-created-resolved-chart',
  imports: [CreatedResolvedComponent],
  styles: HOST_STYLES,
  template: '@defer (on idle) { <op-created-resolved-chart [chartData]="chartData()" /> } @placeholder { <div class="op-deferred-element--placeholder"></div> }',
  changeDetection: ChangeDetectionStrategy.OnPush,
})
export class DeferredCreatedResolvedChartComponent {
  readonly chartData = input.required<string>();
}

@Component({
  selector: 'op-deferred-velocity-chart',
  imports: [VelocityChartComponent],
  styles: HOST_STYLES,
  template: '@defer (on idle) { <op-velocity-chart [chartData]="chartData()" /> } @placeholder { <div class="op-deferred-element--placeholder"></div> }',
  changeDetection: ChangeDetectionStrategy.OnPush,
})
export class DeferredVelocityChartComponent {
  readonly chartData = input.required<string>();
}

@Component({
  selector: 'op-deferred-sprint-work-package-graph',
  imports: [SprintWorkPackageGraphComponent],
  styles: HOST_STYLES,
  template: '@defer (on idle) { <op-sprint-work-package-graph [chartData]="chartData()" /> } @placeholder { <div class="op-deferred-element--placeholder"></div> }',
  changeDetection: ChangeDetectionStrategy.OnPush,
})
export class DeferredSprintWorkPackageGraphComponent {
  readonly chartData = input.required<string>();
}

@Component({
  selector: 'op-deferred-budget-by-cost-type',
  imports: [BudgetByCostTypeComponent],
  styles: HOST_STYLES,
  template: '@defer (on idle) { <op-budget-by-cost-type [chartData]="chartData()" [currency]="currency()" /> } @placeholder { <div class="op-deferred-element--placeholder"></div> }',
  changeDetection: ChangeDetectionStrategy.OnPush,
})
export class DeferredBudgetByCostTypeComponent {
  readonly chartData = input.required<string>();
  readonly currency = input<string>('€');
}

@Component({
  selector: 'op-deferred-actual-costs',
  imports: [ActualCostsComponent],
  styles: HOST_STYLES,
  template: '@defer (on idle) { <op-actual-costs [chartData]="chartData()" [currency]="currency()" /> } @placeholder { <div class="op-deferred-element--placeholder"></div> }',
  changeDetection: ChangeDetectionStrategy.OnPush,
})
export class DeferredActualCostsComponent {
  readonly chartData = input.required<string>();
  readonly currency = input<string>('€');
}

@Component({
  selector: 'op-deferred-project-timeline-graph',
  imports: [ProjectTimelineGraphComponent],
  styles: HOST_STYLES,
  template: `@defer (on idle) {
    <op-project-timeline-graph [phasesData]="phasesData()" [milestonesData]="milestonesData()" [sprintsData]="sprintsData()" />
  } @placeholder { <div class="op-deferred-element--placeholder"></div> }`,
  changeDetection: ChangeDetectionStrategy.OnPush,
})
export class DeferredProjectTimelineGraphComponent {
  readonly phasesData = input.required<string>();
  readonly milestonesData = input.required<string>();
  readonly sprintsData = input<string>('[]');
}

@Component({
  selector: 'op-deferred-wp-embedded-graph',
  imports: [WorkPackageEmbeddedGraphComponent],
  styles: HOST_STYLES,
  template: `@defer (on idle) {
    <op-wp-embedded-graph [datasets]="datasets()" [chartOptions]="chartOptions()" [chartType]="chartType()" [loaded]="loaded()" />
  } @placeholder { <div class="op-deferred-element--placeholder"></div> }`,
  changeDetection: ChangeDetectionStrategy.OnPush,
})
export class DeferredWpEmbeddedGraphComponent implements OnChanges {
  readonly datasets = input<WorkPackageEmbeddedGraphDataset[]>([]);
  readonly chartOptions = input<ChartOptions>({});
  readonly chartType = input<string>('bar');

  // The query can finish before the deferred chart exists, so the chart would
  // see the final datasets as its first change and never show its empty state.
  readonly loaded = signal(false);

  ngOnChanges(changes:SimpleChanges):void {
    if (changes.datasets && !changes.datasets.firstChange) {
      this.loaded.set(true);
    }
  }
}
