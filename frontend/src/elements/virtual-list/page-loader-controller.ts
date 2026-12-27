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

import type { ReactiveController, ReactiveControllerHost } from 'lit';

interface PageHost extends ReactiveControllerHost {
  readonly src:string;
  readonly count:number;
  readonly pageSize:number;
  reload():void;
}

export class PageLoaderController implements ReactiveController {
  private readonly pages = new Map<number, string[]>();
  private readonly requests = new Map<number, AbortController>();
  private readonly failed = new Set<number>();
  private keys?:readonly string[];

  constructor(private readonly host:PageHost) {
    host.addController(this);
  }

  hostDisconnected() {
    this.reset();
  }

  reset(keys?:readonly string[]) {
    this.keys = keys;
    this.requests.forEach((request) => request.abort());
    this.requests.clear();
    this.pages.clear();
    this.failed.clear();
  }

  get hasError() {
    return this.failed.size > 0;
  }

  failedAt(index:number) {
    return this.failed.has(this.pageStart(index));
  }

  retry() {
    this.failed.clear();
    this.host.requestUpdate();
  }

  rowAt(index:number) {
    return this.pages.get(this.pageStart(index))?.[index % this.host.pageSize];
  }

  seed(rows:HTMLElement[]) {
    if (!this.matchesKeys(0, rows)) {
      rows.forEach((row) => row.remove());
      this.failed.add(0);
      this.host.reload();
    } else if (this.validPage(0, rows)) {
      this.cache(0, rows);
    }
  }

  load(indices:readonly number[]) {
    const { count, pageSize } = this.host;
    const prefetch = Math.min(12, pageSize);
    const wanted = new Set<number>();
    for (const index of indices) {
      wanted.add(this.pageStart(index));
      wanted.add(this.pageStart(Math.max(0, index - prefetch)));
      wanted.add(this.pageStart(Math.min(count - 1, index + prefetch)));
    }

    this.pages.forEach((_, offset) => {
      if (!wanted.has(offset) && !wanted.has(offset - pageSize) && !wanted.has(offset + pageSize)) {
        this.pages.delete(offset);
      }
    });
    this.requests.forEach((request, offset) => {
      if (!wanted.has(offset)) {
        request.abort();
        this.requests.delete(offset);
      }
    });
    this.failed.forEach((offset) => {
      if (!wanted.has(offset)) this.failed.delete(offset);
    });

    wanted.forEach((offset) => {
      if (this.pages.has(offset) || this.requests.has(offset) || this.failed.has(offset)) return;

      const request = new AbortController();
      this.requests.set(offset, request);
      const timer = window.setTimeout(() => { void this.fetchPage(offset, request.signal); }, 65);
      request.signal.addEventListener('abort', () => clearTimeout(timer), { once: true });
    });
  }

  private pageStart(index:number) {
    return index - (index % this.host.pageSize);
  }

  private matchesKeys(offset:number, rows:HTMLElement[]) {
    const { keys } = this;
    return !keys || (keys.length === this.host.count && rows.every((row, i) => row.dataset.virtualKey === keys[offset + i]));
  }

  private validPage(offset:number, rows:HTMLElement[]) {
    return rows.length === Math.min(this.host.pageSize, this.host.count - offset)
      && rows.every((row, i) => Number(row.dataset.index) === offset + i && !row.ariaHidden);
  }

  private cache(offset:number, rows:HTMLElement[]) {
    this.pages.set(offset, rows.map((row) => row.outerHTML));
  }

  private async fetchPage(offset:number, signal:AbortSignal) {
    try {
      const url = new URL(this.host.src || window.location.href, window.location.origin);
      url.searchParams.set('offset', String(offset));
      const response = await fetch(url, { signal });
      if (!response.ok) throw new Error(response.statusText);

      const html = await response.text();
      if (signal.aborted) return;

      const template = document.createElement('template');
      template.innerHTML = html;
      const list = template.content.querySelector('[data-virtual-viewport] > [data-virtual-rows]');
      const rows = Array.from(list?.querySelectorAll<HTMLElement>(':scope > [data-index]') ?? []);
      const changed = rows.length > 0 && Number(rows[0].ariaSetSize) !== this.host.count;
      if (response.status === 204 || changed || !this.matchesKeys(offset, rows)) {
        this.failed.add(offset);
        this.host.reload();
        return;
      }

      if (!this.validPage(offset, rows)) throw new Error('Unexpected virtual list range');
      this.cache(offset, rows);
    } catch {
      if (!signal.aborted) this.failed.add(offset);
    } finally {
      if (!signal.aborted) {
        this.requests.delete(offset);
        this.host.requestUpdate();
      }
    }
  }
}
