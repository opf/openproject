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

import type { FrameElement } from '@hotwired/turbo';
import { VirtualizerController, type VirtualItem } from '@tanstack/lit-virtual';
import { ReactiveElement, type PropertyValues } from 'lit';
import { customElement, property, query } from 'lit/decorators.js';
import { PageLoaderController } from './page-loader-controller';

@customElement('op-virtual-list')
export class VirtualListElement extends ReactiveElement {
  @property({ type: Number })
  count = 0;

  @property({ type: Number, attribute: 'page-size' })
  pageSize = 32;

  @property()
  src = '';

  @query(':scope > [data-virtual-viewport]')
  private declare readonly viewport:HTMLElement|null;

  @query(':scope > [data-virtual-viewport] > [data-virtual-rows]')
  private declare readonly list:HTMLElement|null;

  private readonly pages = new PageLoaderController(this);
  private readonly controller = new VirtualizerController<HTMLElement, HTMLElement>(this, {
    count: 0,
    getScrollElement: () => this.viewport,
    estimateSize: () => 88,
    overscan: 8,
  });

  private readonly virtualizer = this.controller.getVirtualizer();
  private resetPending = true;
  private pendingReveal?:{ index:number; mounted:boolean; resolve:(row:HTMLElement|null) => void };

  protected override createRenderRoot() {
    return this;
  }

  override connectedCallback() {
    this.resetPending = true;
    super.connectedCallback();
    this.addEventListener('turbo:morph-element', this.onMorph);
    this.addEventListener('click', this.onClick);
  }

  override disconnectedCallback() {
    this.finishReveal(null);
    this.removeEventListener('turbo:morph-element', this.onMorph);
    this.removeEventListener('click', this.onClick);
    super.disconnectedCallback();
  }

  reveal(index:number):Promise<HTMLElement|null> {
    if (!this.isConnected || index < 0 || index >= this.count) return Promise.resolve(null);

    this.scrollToIndex(index);
    return new Promise((resolve) => {
      this.pendingReveal = { index, mounted: false, resolve };
      this.requestUpdate();
    });
  }

  private finishReveal(row:HTMLElement|null) {
    this.pendingReveal?.resolve(row);
    this.pendingReveal = undefined;
  }

  scrollToIndex(index:number) {
    this.finishReveal(null);
    this.virtualizer.scrollToIndex(index, { align: 'center' });
  }

  reload() {
    const frame = this.closest<FrameElement>('turbo-frame[src]');
    if (frame && !frame.hasAttribute('busy')) void frame.reload();
  }

  private readonly onMorph = (event:Event) => {
    if (event.target !== this) return;

    this.resetPending = true;
    this.requestUpdate();
  };

  private readonly onClick = (event:MouseEvent) => {
    if (!(event.target instanceof Element)) return;

    const button = event.target.closest('button');
    if (button?.closest('op-virtual-list') !== this) return;

    if (button.hasAttribute('data-virtual-retry')) this.pages.retry();
    if (button.dataset.virtualJump) this.scrollToIndex(Number(button.dataset.virtualJump));
  };

  protected override willUpdate(changed:PropertyValues<this>) {
    if (!this.isConnected || (!this.resetPending && !changed.size)) return;

    const { list } = this;
    if (!list) return;

    this.finishReveal(null);
    const keys = this.viewport?.dataset.virtualKeys;
    this.pages.reset(keys ? JSON.parse(keys) as string[] : undefined);
    if (!list.hasAttribute('data-windowed')) {
      this.pages.seed(this.rows(list));
    } else {
      list.replaceChildren();
    }
    list.setAttribute('data-windowed', '');
    list.style.position = 'relative';
    list.style.overflow = 'clip';
    this.resetPending = false;
    this.controller.setOptions({ count: this.count });
    this.virtualizer.measure();
  }

  protected override updated() {
    if (!this.isConnected) return;

    const { viewport, list } = this;
    if (!viewport || !list) return;

    const items = this.virtualizer.getVirtualItems();
    const { range } = this.virtualizer;
    if (!range) {
      list.style.height = `${this.virtualizer.getTotalSize()}px`;
      viewport.setAttribute('aria-busy', 'false');
      return;
    }

    this.pages.load(items.map(({ index }) => index));
    const count = this.mountRows(items, viewport, list);
    if (this.pendingReveal) {
      const { index, mounted } = this.pendingReveal;
      const row = list.querySelector<HTMLElement>(`:scope > [data-index="${index}"]`);
      if (row && !row.ariaHidden) this.finishReveal(row);
      else if ((mounted && !row) || this.pages.failedAt(index)) this.finishReveal(null);
      else if (row) this.pendingReveal.mounted = true;
    }
    const loading = count < items.length && !this.pages.hasError;
    viewport.setAttribute('aria-busy', String(loading));
    const error = this.querySelector<HTMLElement>(':scope > [data-virtual-error]');
    if (error) error.hidden = !this.pages.hasError;
    const stats = this.querySelector<HTMLElement>(':scope > [data-virtual-controls] [data-virtual-stats]');
    if (stats) {
      stats.textContent = `${range.startIndex + 1}–${range.endIndex + 1} · ${count} ${stats.dataset.unit}`
        + (loading ? ` · ${stats.dataset.loading}` : '');
    }
  }

  private rows(list:HTMLElement) {
    return Array.from(list.querySelectorAll<HTMLElement>(':scope > [data-index]'));
  }

  private mountRows(items:VirtualItem[], viewport:HTMLElement, list:HTMLElement):number {
    const mounted = new Map<number, HTMLElement>();
    const wanted = new Set(items.map(({ index }) => index));
    const atEnd = wanted.has(this.count - 1) && viewport.scrollHeight - viewport.clientHeight - viewport.scrollTop < 1;
    for (const row of this.rows(list)) {
      const index = Number(row.dataset.index);
      if (!wanted.has(index) || (row.ariaHidden && this.pages.rowAt(index))) {
        if (row.contains(document.activeElement)) viewport.focus({ preventScroll: true });
        row.remove();
      } else {
        mounted.set(index, row);
      }
    }
    this.virtualizer.measureElement(null);

    list.style.height = `${this.virtualizer.getTotalSize()}px`;
    let next:HTMLElement|null = null;
    const rows:HTMLElement[] = [];
    for (const { index, start, size } of [...items].reverse()) {
      const row:HTMLElement = mounted.get(index) ?? this.insertRow(list, index, next);
      row.style.position = 'absolute';
      row.style.insetInline = '0';
      row.style.top = `${start}px`;
      if (row.ariaHidden) {
        row.style.height = `${size}px`;
      } else {
        rows.push(row);
      }
      next = row;
    }

    rows.forEach((row) => this.virtualizer.measureElement(row));
    if (atEnd) viewport.scrollTop = viewport.scrollHeight;
    return rows.length;
  }

  private insertRow(list:HTMLElement, index:number, next:HTMLElement|null):HTMLElement {
    const html = this.pages.rowAt(index);
    const template = document.createElement('template');
    template.innerHTML = html ?? this.querySelector<HTMLTemplateElement>(':scope > [data-virtual-placeholder]')!.innerHTML;
    const row = template.content.firstElementChild as HTMLElement;
    row.dataset.index = String(index);
    return list.insertBefore(row, next);
  }
}
