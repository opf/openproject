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

import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import { VirtualListElement } from './virtual-list-element';
import { PageLoaderController } from './page-loader-controller';

function page(offset:number, label = 'Item') {
  const rows = Array.from({ length: Math.min(32, 10000 - offset) }, (_, i) => (
    `<li data-index="${offset + i}" aria-setsize="10000" style="height:88px">${label} ${offset + i}</li>`
  ));
  return `<div data-virtual-viewport style="height:176px;overflow:auto">
    <ul data-virtual-rows>${rows.join('')}</ul>
  </div>`;
}

function content(label = 'Item') {
  return `<button data-virtual-jump="9999">Last</button>
    <div data-virtual-error hidden><button data-virtual-retry>Retry</button></div>
    <template data-virtual-placeholder><li aria-hidden="true"></li></template>
    ${page(0, label)}`;
}

function list() {
  const element = document.createElement('op-virtual-list') as VirtualListElement;
  element.setAttribute('src', '/items?filter=open');
  element.setAttribute('count', '10000');
  element.setAttribute('page-size', '32');
  element.innerHTML = content();
  return element;
}

describe('op-virtual-list', () => {
  let host:VirtualListElement;

  beforeEach(async () => {
    host = list();
    document.body.append(host);
    await host.updateComplete;
  });

  afterEach(() => {
    host.remove();
    vi.unstubAllGlobals();
  });

  it('adopts the original rows and scopes jump controls to their nearest list', async () => {
    expect(host).toBeInstanceOf(VirtualListElement);
    const first = host.querySelector('[data-index="0"]')!;
    const nested = list();
    first.append(nested);
    await nested.updateComplete;
    const jump = vi.spyOn(nested, 'scrollToIndex').mockImplementation(() => {});
    const outerJump = vi.spyOn(host, 'scrollToIndex');
    nested.querySelector('button')!.click();

    expect(jump).toHaveBeenCalledWith(9999);
    expect(outerJump).not.toHaveBeenCalled();
    expect(host.querySelector('[data-index="0"]')).toBe(first);
    expect(first.querySelector('[data-index="0"]')).toBeInTheDocument();
  });

  it('discards in-flight responses when Turbo morphs the list without changing its count', async () => {
    const signals:AbortSignal[] = [];
    let finish!:(response:Response) => void;
    const pending = new Promise<Response>((resolve) => { finish = resolve; });
    vi.stubGlobal('fetch', vi.fn((url:URL, options:RequestInit) => {
      signals.push(options.signal!);
      return pending;
    }));

    host.scrollToIndex(9999);
    await vi.waitFor(() => expect(signals.length).toBeGreaterThan(0));
    host.innerHTML = content('New');
    host.dispatchEvent(new CustomEvent('turbo:morph-element'));
    await host.updateComplete;
    expect(signals.every((signal) => signal.aborted)).toBe(true);
    finish(new Response(page(9984, 'Old')));
    await vi.waitFor(() => expect(host.querySelector('[data-index="0"]')).toHaveTextContent('New 0'));
    expect(host).not.toHaveTextContent('Old');
  });

  it('drops old rows when reconnecting with a different source of the same size', async () => {
    host.remove();
    host.setAttribute('src', '/items?filter=closed');
    await host.updateComplete;
    vi.stubGlobal('fetch', vi.fn((url:URL) => Promise.resolve(new Response(page(0, url.searchParams.get('filter')!)))));
    document.body.append(host);

    await vi.waitFor(() => expect(host.querySelector('[data-index="0"]')).toHaveTextContent('closed 0'));
  });

  it('retries a failed page and replaces placeholders with the requested server rows', async () => {
    let failed = true;
    vi.stubGlobal('fetch', vi.fn((url:URL) => {
      const offset = Number(url.searchParams.get('offset'));
      const status = failed || url.searchParams.get('filter') !== 'open' ? 500 : 200;
      return Promise.resolve(new Response(page(offset), { status }));
    }));
    host.scrollToIndex(5000);
    await vi.waitFor(() => expect(host.querySelector('[data-virtual-error]')).toBeVisible());
    failed = false;
    host.querySelector<HTMLButtonElement>('[data-virtual-retry]')!.click();
    await vi.waitFor(() => expect(host.querySelector('[data-index="5000"]')).toHaveTextContent('Item 5000'));
    expect(host.querySelector('[data-virtual-error]')).not.toBeVisible();
    expect(host.querySelector('[data-index="0"]')).toBeNull();
  });

  it('loads disjoint windows independently and cancels them on disconnect', async () => {
    const offsets:number[] = [];
    const signals:AbortSignal[] = [];
    vi.stubGlobal('fetch', vi.fn((url:URL, options:RequestInit) => {
      offsets.push(Number(url.searchParams.get('offset')));
      signals.push(options.signal!);
      return new Promise<Response>(() => {});
    }));

    const pages = new PageLoaderController(host);
    pages.load([0, 9999]);
    await vi.waitFor(() => expect(offsets).toEqual([0, 9984]));
    host.remove();
    expect(signals.every((signal) => signal.aborted)).toBe(true);
  });
});
