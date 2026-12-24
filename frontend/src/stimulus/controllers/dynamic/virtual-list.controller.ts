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

import { Controller } from '@hotwired/stimulus';
import type { FrameElement } from '@hotwired/turbo';
import {
  elementScroll,
  observeElementOffset,
  observeElementRect,
  type VirtualItem,
  Virtualizer,
} from '@tanstack/virtual-core';

export default class VirtualListController extends Controller {
  static targets = ['viewport', 'list', 'stats', 'error', 'placeholder'];
  static values = { count: Number, pageSize: Number, src: String };

  declare readonly viewportTarget:HTMLElement;
  declare readonly listTarget:HTMLUListElement;
  declare readonly statsTarget:HTMLElement;
  declare readonly errorTarget:HTMLElement;
  declare readonly placeholderTarget:HTMLTemplateElement;
  declare readonly srcValue:string;
  declare readonly countValue:number;
  declare readonly pageSizeValue:number;

  private virtualizer:Virtualizer<HTMLElement, HTMLLIElement>;
  private cleanup:() => void;
  private frame = 0;
  private readonly pages = new Map<number, string[]>();
  private readonly requests = new Map<number, AbortController>();
  private readonly failed = new Set<number>();

  connect() {
    const initial = this.rows().filter((row) => !row.ariaHidden);
    const pageLength = Math.min(this.countValue, this.pageSizeValue);
    if (initial.length === pageLength && initial[0]?.dataset.index === '0') {
      this.cachePage(0, initial);
    }

    this.listTarget.style.position = 'relative';
    this.listTarget.style.overflow = 'clip';
    this.virtualizer = new Virtualizer({
      count: this.countValue,
      getScrollElement: () => this.viewportTarget,
      estimateSize: () => 88,
      overscan: 8,
      observeElementRect,
      observeElementOffset,
      scrollToFn: elementScroll,
      onChange: () => this.scheduleRender(),
    });
    /* eslint-disable no-underscore-dangle -- TanStack Virtual Core adapter lifecycle */
    this.cleanup = this.virtualizer._didMount();
    this.virtualizer._willUpdate();
    /* eslint-enable no-underscore-dangle */
    this.scheduleRender();
  }

  disconnect() {
    this.cleanup();
    cancelAnimationFrame(this.frame);
    this.frame = 0;
    this.requests.forEach((request) => request.abort());
    this.requests.clear();
    this.pages.clear();
    this.failed.clear();
  }

  refresh() {
    this.disconnect();
    this.connect();
  }

  jump({ params }:{ params:{ index:number } }) {
    this.virtualizer.scrollToIndex(params.index, { align: 'center' });
  }

  retry() {
    this.failed.clear();
    this.scheduleRender();
  }

  private rows():HTMLLIElement[] {
    return Array.from(this.listTarget.querySelectorAll<HTMLLIElement>(':scope > li[data-index]'));
  }

  private scheduleRender() {
    if (!this.frame) {
      this.frame = requestAnimationFrame(() => {
        this.frame = 0;
        this.renderWindow();
      });
    }
  }

  private renderWindow() {
    const items = this.virtualizer.getVirtualItems();
    const range = this.virtualizer.range;
    if (!range) return;

    this.loadPages(items[0].index, items[items.length - 1].index);
    const count = this.mountRows(items);
    const loading = count < items.length && !this.failed.size;
    this.errorTarget.hidden = !this.failed.size;
    this.viewportTarget.setAttribute('aria-busy', String(loading));
    this.statsTarget.textContent = `${range.startIndex + 1}–${range.endIndex + 1} · ${count} ${this.statsTarget.dataset.unit}`
      + (loading ? ` · ${this.statsTarget.dataset.loading}` : '');
  }

  private mountRows(items:VirtualItem[]):number {
    const mounted = new Map<number, HTMLLIElement>();
    const first = items[0].index;
    const last = items[items.length - 1].index;
    const viewport = this.viewportTarget;
    const atEnd = last === this.countValue - 1
      && viewport.scrollHeight - viewport.clientHeight - viewport.scrollTop < 1;
    for (const row of this.rows()) {
      const index = Number(row.dataset.index);
      if (index < first || index > last || (row.ariaHidden && this.pages.has(this.pageStart(index)))) {
        if (row.contains(document.activeElement)) viewport.focus({ preventScroll: true });
        row.remove();
      } else {
        mounted.set(index, row);
      }
    }
    this.virtualizer.measureElement(null);

    const list = this.listTarget;
    list.style.height = `${this.virtualizer.getTotalSize()}px`;
    let next:HTMLLIElement|null = null;
    const cards:HTMLLIElement[] = [];
    for (const { index, start, size } of [...items].reverse()) {
      const row:HTMLLIElement = mounted.get(index) ?? this.insertRow(index, next);
      row.style.position = 'absolute';
      row.style.insetInline = '0';
      row.style.top = `${start}px`;
      if (row.ariaHidden) {
        row.style.height = `${size}px`;
      } else {
        cards.push(row);
      }
      next = row;
    }

    cards.forEach((row) => this.virtualizer.measureElement(row));
    if (atEnd) viewport.scrollTop = viewport.scrollHeight;
    return cards.length;
  }

  private insertRow(index:number, next:HTMLLIElement|null):HTMLLIElement {
    const html = this.pages.get(this.pageStart(index))?.[index % this.pageSizeValue];
    const template = document.createElement('template');
    template.innerHTML = html ?? this.placeholderTarget.innerHTML;
    const row = template.content.firstElementChild as HTMLLIElement;
    row.dataset.index = String(index);
    return this.listTarget.insertBefore(row, next);
  }

  private cachePage(offset:number, rows:HTMLLIElement[]) {
    this.pages.set(offset, rows.map((row) => row.outerHTML));
  }

  private pageStart(index:number) {
    return index - (index % this.pageSizeValue);
  }

  private loadPages(first:number, last:number) {
    const start = this.pageStart(Math.max(0, first - 8));
    const end = this.pageStart(Math.min(this.countValue - 1, last + 8));
    this.pages.forEach((_, offset) => {
      if (offset < start - this.pageSizeValue || offset > end + this.pageSizeValue) {
        this.pages.delete(offset);
      }
    });
    this.requests.forEach((request, offset) => {
      if (offset < start || offset > end) {
        request.abort();
        this.requests.delete(offset);
      }
    });
    this.failed.forEach((offset) => {
      if (offset < start || offset > end) this.failed.delete(offset);
    });

    for (let offset = start; offset <= end; offset += this.pageSizeValue) {
      if (!this.pages.has(offset) && !this.requests.has(offset) && !this.failed.has(offset)) {
        const request = new AbortController();
        this.requests.set(offset, request);
        const timer = window.setTimeout(() => { void this.fetchPage(offset, request.signal); }, 65);
        request.signal.addEventListener('abort', () => clearTimeout(timer), { once: true });
      }
    }
  }

  private async fetchPage(offset:number, signal:AbortSignal) {
    const url = new URL(this.srcValue || window.location.href, window.location.origin);
    url.searchParams.set('offset', String(offset));
    try {
      const response = await fetch(url, { signal });
      if (!response.ok) throw new Error(response.statusText);

      const template = document.createElement('template');
      template.innerHTML = await response.text();
      if (signal.aborted) return;

      const rows = Array.from(template.content.querySelectorAll<HTMLLIElement>(
        '[data-virtual-list-target="list"] > li[data-index]',
      ));
      const frame = this.element.closest<FrameElement>('turbo-frame[src]');
      const changed = rows.length > 0 && Number(rows[0].getAttribute('aria-setsize')) !== this.countValue;
      if (frame && (response.status === 204 || changed)) {
        this.failed.add(offset);
        if (!frame.hasAttribute('busy')) await frame.reload();
        return;
      }
      if (rows.length !== Math.min(this.pageSizeValue, this.countValue - offset)
        || rows.some((row, i) => Number(row.dataset.index) !== offset + i)) {
        throw new Error('Unexpected card range');
      }

      this.cachePage(offset, rows);
    } catch {
      if (!signal.aborted) this.failed.add(offset);
    } finally {
      if (!signal.aborted) {
        this.requests.delete(offset);
        this.scheduleRender();
      }
    }
  }
}
