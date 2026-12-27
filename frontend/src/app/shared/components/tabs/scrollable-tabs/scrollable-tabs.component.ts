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

import { AfterViewInit, ChangeDetectionStrategy, ChangeDetectorRef, Component, ElementRef, EventEmitter, Input, Injector, OnChanges, Output, SimpleChanges, ViewChild, inject } from '@angular/core';
import { TabDefinition } from 'core-app/shared/components/tabs/tab.interface';
import { Observable } from 'rxjs';
import { share } from 'rxjs/operators';
import { UntilDestroyedMixin } from 'core-app/shared/helpers/angular/until-destroyed.mixin';
import { I18nService } from 'core-app/core/i18n/i18n.service';
import { isRtl, toInlineDistance } from 'core-common/text-direction';

@Component({
  templateUrl: 'scrollable-tabs.component.html',
  selector: 'op-scrollable-tabs',
  styleUrls: ['./scrollable-tabs.component.sass'],
  changeDetection: ChangeDetectionStrategy.OnPush,
  standalone: false,
})
export class ScrollableTabsComponent extends UntilDestroyedMixin implements AfterViewInit, OnChanges {
  private cdRef = inject(ChangeDetectorRef);
  private I18n = inject(I18nService);
  injector = inject(Injector);

  @ViewChild('scrollContainer', { static: true }) scrollContainer:ElementRef<HTMLElement>;

  @ViewChild('scrollPane', { static: true }) scrollPane:ElementRef<HTMLUListElement>;

  @ViewChild('scrollRightBtn', { static: true }) scrollRightBtn:ElementRef<HTMLButtonElement>;

  @ViewChild('scrollLeftBtn', { static: true }) scrollLeftBtn:ElementRef<HTMLButtonElement>;

  @Input() public currentTabId:string|null = null;

  @Input() public tabs:TabDefinition[] = [];

  @Input() public classes:string[] = [];

  @Input() public hideLeftButton = true;

  @Input() public hideRightButton = true;

  @Output() public tabSelected = new EventEmitter<TabDefinition>();

  public text = {
    scrollLeft: this.I18n.t(isRtl() ? 'js.label_scroll_right' : 'js.label_scroll_left'),
    scrollRight: this.I18n.t(isRtl() ? 'js.label_scroll_left' : 'js.label_scroll_right'),
  };

  counters:Record<string, Observable<number>> = {};

  private container:Element;

  private pane:Element;

  private resizeObserver:ResizeObserver;

  private debouncedTabActivationTimeout:ReturnType<typeof setTimeout>|null;

  private dragTargetStack = 0;

  ngAfterViewInit():void {
    this.container = this.scrollContainer.nativeElement;
    this.pane = this.scrollPane.nativeElement;

    this.resizeObserver = new ResizeObserver(() => this.updateScrollableArea());
    this.resizeObserver.observe(this.container);
  }

  override ngOnDestroy():void {
    this.resizeObserver?.disconnect();
    super.ngOnDestroy();
  }

  ngOnChanges(_changes:SimpleChanges):void {
    if (this.pane) {
      this.updateScrollableArea();
    }
  }

  counter(tab:TabDefinition):Observable<number>|null {
    if (!tab.counter) {
      return null;
    }

    if (!this.counters[tab.id]) {
      this.counters[tab.id] = tab.counter(this.injector).pipe(share());
    }

    return this.counters[tab.id];
  }

  private updateScrollableArea():void {
    if (!this.pane || !this.container) {
      return;
    }

    this.determineScrollButtonVisibility();
    if (this.currentTabId != null) {
      this.scrollIntoVisibleArea(this.currentTabId);
    }
  }

  public clickTab(tab:TabDefinition, event:Event):void {
    event.preventDefault();

    if (tab.disable !== undefined) {
      return;
    }

    this.currentTabId = tab.id;
    this.tabSelected.emit(tab);

    // Override history to avoid that browser back leads you to a different tab instead of the page you originated from
    if (tab.path) {
      const historyMethod = document.referrer !== '' ? 'replaceState' : 'pushState';
      history[historyMethod](null, '', tab.path);
    }
  }

  public startDebouncedTabActivation(tab:TabDefinition):void {
    // 'dragenter' events are always fired before 'dragleave' events. Hence, when dragging directly from one tab to
    // another, first the dragenter of the new tab is fired, before we get a dragleave from the old one.
    // Therefor we keep the drag stack, which can raise from 0 to 2. And we only clear the debounced tab activation
    // completely when we fully leave tabs (which means, drag stack is 0).
    this.dragTargetStack += 1;

    if (this.debouncedTabActivationTimeout !== null) {
      this.clearDebouncedTabActivation();
    }

    this.debouncedTabActivationTimeout = setTimeout(() => {
      this.currentTabId = tab.id;
      this.tabSelected.emit(tab);

      this.debouncedTabActivationTimeout = null;
    }, 300);
  }

  public cancelDebouncedTabActivation():void {
    this.dragTargetStack -= 1;

    if (this.dragTargetStack === 0) {
      this.clearDebouncedTabActivation();
    }
  }

  private clearDebouncedTabActivation():void {
    if (this.debouncedTabActivationTimeout !== null) {
      clearTimeout(this.debouncedTabActivationTimeout);
      this.debouncedTabActivationTimeout = null;
    }
  }

  public onScroll():void {
    this.determineScrollButtonVisibility();
  }

  private determineScrollButtonVisibility() {
    const scrolled = toInlineDistance(this.pane.scrollLeft, this.pane);
    this.hideLeftButton = (scrolled <= 0);
    this.hideRightButton = (this.pane.scrollWidth - scrolled <= this.container.clientWidth);

    this.cdRef.detectChanges();
  }

  public scrollRight():void {
    this.pane.scrollLeft += toInlineDistance(this.container.clientWidth, this.pane);
  }

  public scrollLeft():void {
    this.pane.scrollLeft -= toInlineDistance(this.container.clientWidth, this.pane);
  }

  public disabledReason(tab:TabDefinition):string|undefined {
    return typeof tab.disable === 'string' ? tab.disable : undefined;
  }

  private scrollIntoVisibleArea(tabId:string) {
    const tab = this.pane.querySelector<HTMLElement>(`[data-tab-id="${CSS.escape(tabId)}"]`);
    if (!tab) {
      return;
    }

    const tabEndsAt = getInlineEnd(tab);

    if (toInlineDistance(this.pane.scrollLeft, this.pane) + this.container.clientWidth < tabEndsAt) {
      const scrollTo = tabEndsAt - this.container.clientWidth + 40; // 40px to not overlap by buttons
      this.pane.scrollLeft = toInlineDistance(scrollTo, this.pane);
    }
  }
}

function getInlineEnd(el:HTMLElement) {
  const offsetParent = el.offsetParent ?? document.body;
  const elRect = el.getBoundingClientRect();
  const parentRect = offsetParent.getBoundingClientRect();
  const { borderLeftWidth, borderRightWidth } = getComputedStyle(offsetParent);

  return isRtl(el)
    ? parentRect.right - elRect.right - parseFloat(borderRightWidth) + el.offsetWidth
    : elRect.left - parentRect.left - parseFloat(borderLeftWidth) + el.offsetWidth;
}
