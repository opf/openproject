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
  const rows = Array.from({ length: Math.min(32, 10000 - offset) }, (_, i) => {
    const index = offset + i;
    const details = index % 2 === 0 ? 'Review the release notes and update the project plan before the next sprint.' : '';
    return `<li data-index="${index}" data-virtual-key="${index}" aria-setsize="10000">
      <article tabindex="0" style="padding:12px">${label} ${index} ${details}</article>
    </li>`;
  });
  return `<div data-virtual-viewport tabindex="0" style="height:176px;overflow:auto;overflow-anchor:none">
    <ul data-virtual-rows style="margin:0;padding:0;list-style:none;font:16px/20px monospace">${rows.join('')}</ul>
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

  it('remeasures wrapping cards while scrolled and keeps the last card reachable', async () => {
    vi.stubGlobal('fetch', vi.fn((url:URL) => {
      const offset = Number(url.searchParams.get('offset'));
      return Promise.resolve(new Response(page(offset)));
    }));
    const viewport = host.querySelector<HTMLElement>('[data-virtual-viewport]')!;

    function checkWindow(index:number) {
      expect(viewport).toHaveAttribute('aria-busy', 'false');
      const rows = Array.from(viewport.querySelectorAll('li'));
      expect(rows.length).toBeLessThan(host.pageSize);
      const bounds = rows.map((row) => row.getBoundingClientRect());
      expect(new Set(bounds.map((rect) => rect.height)).size).toBeGreaterThan(1);
      for (let i = 1; i < bounds.length; i++) {
        expect(bounds[i].top).toBeCloseTo(bounds[i - 1].bottom, 0);
      }

      const card = viewport.querySelector(`[data-index="${index}"] article`);
      expect(card).toHaveTextContent(`Item ${index}`);
      const rect = card!.getBoundingClientRect();
      const visible = viewport.getBoundingClientRect();
      expect(rect.bottom).toBeGreaterThan(visible.top);
      expect(rect.top).toBeLessThan(visible.bottom);
      return rect;
    }

    viewport.style.width = '480px';
    host.scrollToIndex(5000);
    const wide = await vi.waitFor(() => checkWindow(5000));
    viewport.style.width = '200px';
    await vi.waitFor(() => expect(checkWindow(5000).height).toBeGreaterThan(wide.height));

    host.scrollToIndex(9999);
    await vi.waitFor(() => {
      const last = checkWindow(9999);
      const visible = viewport.getBoundingClientRect();
      expect(last.top).toBeGreaterThanOrEqual(visible.top);
      expect(last.bottom).toBeLessThanOrEqual(visible.bottom);
    });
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

  it('restores focus by key after a Turbo reorder moves the card to a different page', async () => {
    const keys = Array.from({ length: host.count }, (_, i) => String(i));
    [keys[0], keys[142]] = [keys[142], keys[0]];
    const reordered = (offset:number) => page(offset)
      .replace(/data-virtual-key="(\d+)"/g, (_, index:string) => `data-virtual-key="${keys[Number(index)]}"`);
    vi.stubGlobal('fetch', vi.fn((url:URL) => Promise.resolve(new Response(reordered(Number(url.searchParams.get('offset')))))));

    host.querySelector<HTMLElement>('[data-index="0"] article')!.focus();
    host.dispatchEvent(new CustomEvent('turbo:before-morph-element'));
    host.innerHTML = content().replace(page(0), reordered(0));
    const viewport = host.querySelector<HTMLElement>('[data-virtual-viewport]')!;
    viewport.dataset.virtualKeys = JSON.stringify(keys);
    host.dispatchEvent(new CustomEvent('turbo:morph-element'));

    await vi.waitFor(() => {
      const card = host.querySelector('[data-index="142"][data-virtual-key="0"] article');
      expect(card).toHaveFocus();
      expect(card!.getBoundingClientRect().top).toBeCloseTo(viewport.getBoundingClientRect().top, 0);
    });
  });

  it('keeps focus on the viewport if the focused card is gone after a refresh', async () => {
    host.querySelector<HTMLElement>('[data-index="0"] article')!.focus();
    host.dispatchEvent(new CustomEvent('turbo:before-morph-element'));
    host.innerHTML = content().replace('data-virtual-key="0"', 'data-virtual-key="other"');
    host.dispatchEvent(new CustomEvent('turbo:morph-element'));
    await host.updateComplete;

    expect(host.querySelector('[data-virtual-viewport]')).toHaveFocus();
    expect(host.querySelector('[data-virtual-key="other"] article')).not.toHaveFocus();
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

  it('reloads instead of displaying a reordered page whose total stayed the same', async () => {
    const reload = vi.spyOn(host, 'reload');
    const keys = Array.from({ length: host.count }, (_, index) => String(index));
    host.innerHTML = content();
    host.querySelector<HTMLElement>('[data-virtual-viewport]')!.dataset.virtualKeys = JSON.stringify(keys);
    host.dispatchEvent(new CustomEvent('turbo:morph-element'));
    await host.updateComplete;
    vi.stubGlobal('fetch', vi.fn((url:URL) => {
      const offset = Number(url.searchParams.get('offset'));
      return Promise.resolve(new Response(page(offset).replace('data-virtual-key="5000"', 'data-virtual-key="42"')));
    }));

    expect(await host.reveal(5000)).toBeNull();
    expect(reload).toHaveBeenCalledOnce();
    expect(host.querySelector('[data-index="5000"] article')).toBeNull();
  });

  it('abandons a pending reveal when its placeholder is evicted', async () => {
    vi.stubGlobal('fetch', vi.fn(() => new Promise<Response>(() => {})));
    const target = host.reveal(5000);
    await vi.waitFor(() => expect(host.querySelector('[data-index="5000"][aria-hidden]')).toBeInTheDocument());
    host.querySelector<HTMLElement>('[data-virtual-viewport]')!.scrollTop = 0;
    expect(await target).toBeNull();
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
