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

import { setupStimulusTest, type StimulusTestContext } from 'core-stimulus/test-helpers';
import type { TurboVirtualListElement } from 'turbo-virtual';
import VirtualListController from './virtual-list.controller';

describe('VirtualListController', () => {
  let ctx:StimulusTestContext;
  let frame:HTMLElement & { loaded:Promise<void>; reload:() => Promise<void> };
  let list:TurboVirtualListElement;

  const button = (name:string) => Array.from(ctx.container.querySelectorAll('button')).find(({ textContent }) => textContent === name)!;
  const fire = (type:string) => list.dispatchEvent(new CustomEvent(type, { bubbles: true, cancelable: true }));

  beforeEach(async () => {
    ctx = await setupStimulusTest({ controllers: { 'virtual-list': VirtualListController } });
    await ctx.mount(`
      <turbo-frame src="/list">
        <div data-controller="virtual-list" data-action="turbo-virtual:stale->virtual-list#refresh turbo-virtual:error->virtual-list#showError">
          <button data-action="virtual-list#jump" data-virtual-list-position-param="0.5">Middle</button>
          <div data-virtual-list-target="error" role="alert" hidden><button data-action="virtual-list#retry">Retry</button></div>
          <turbo-virtual-list data-virtual-list-target="list" src="/rows" keys="row_1 row_2 row_3" version="1" style="display:block;height:100px;overflow:auto">
            <ul data-turbo-virtual-list><li id="row_1">1</li><li id="row_2">2</li><li id="row_3">3</li></ul>
          </turbo-virtual-list>
        </div>
      </turbo-frame>`);
    list = ctx.container.querySelector('turbo-virtual-list')!;
    frame = ctx.container.querySelector('turbo-frame')!;
    Object.defineProperty(frame, 'loaded', { configurable: true, value: Promise.resolve() });
    frame.setAttribute('complete', '');
    frame.reload = vi.fn(() => Promise.resolve());
  });

  afterEach(() => { ctx.dispose(); });

  it('jumps to a position in the whole list', () => {
    const reveal = vi.spyOn(list, 'reveal').mockResolvedValue(null);
    button('Middle').click();
    expect(reveal).toHaveBeenCalledWith('row_2');
  });

  it('reloads the frame of a stale list', async () => {
    vi.spyOn(list, 'stale', 'get').mockReturnValue(true);
    fire('turbo-virtual:stale');
    await vi.waitFor(() => { expect(frame.reload).toHaveBeenCalledTimes(1); });
  });

  it('does not reload when a load under way has brought the new order', async () => {
    let finish!:() => void;
    const loaded = new Promise<void>((resolve) => { finish = resolve; });
    Object.defineProperty(frame, 'loaded', { value: loaded });
    const stale = vi.spyOn(list, 'stale', 'get').mockReturnValue(true);
    fire('turbo-virtual:stale');
    stale.mockReturnValue(false);
    finish();
    await loaded;
    await ctx.nextFrame();
    expect(frame.reload).not.toHaveBeenCalled();
  });

  // As Turbo does it: `loaded` also resolves after a failure, and only a load that succeeded sets `complete`.
  const failReload = () => {
    vi.mocked(frame.reload).mockImplementation(() => {
      frame.removeAttribute('complete');
      return Promise.resolve();
    });
  };

  it('offers to retry when the reload of a stale list fails', async () => {
    const alert = ctx.container.querySelector<HTMLElement>('[role="alert"]')!;
    const stale = vi.spyOn(list, 'stale', 'get').mockReturnValue(true);
    failReload();
    fire('turbo-virtual:stale');
    await vi.waitFor(() => { expect(alert).toBeVisible(); });

    button('Retry').click();
    expect(alert).not.toBeVisible();
    await vi.waitFor(() => { expect(alert).toBeVisible(); });
    expect(frame.reload).toHaveBeenCalledTimes(2);

    vi.mocked(frame.reload).mockImplementation(() => {
      frame.setAttribute('complete', '');
      stale.mockReturnValue(false);
      return Promise.resolve();
    });
    button('Retry').click();
    await vi.waitFor(() => { expect(frame.reload).toHaveBeenCalledTimes(3); });
    await ctx.nextFrame();
    expect(alert).not.toBeVisible();
  });

  it('keeps the list when the reload answers with an error page', async () => {
    const alert = ctx.container.querySelector<HTMLElement>('[role="alert"]')!;
    vi.spyOn(list, 'stale', 'get').mockReturnValue(true);
    const missing = new CustomEvent('turbo:frame-missing', {
      bubbles: true, cancelable: true, detail: { response: new Response('', { status: 500 }) },
    });
    vi.mocked(frame.reload).mockImplementation(() => {
      frame.dispatchEvent(missing);
      return Promise.resolve();
    });
    fire('turbo-virtual:stale');
    await vi.waitFor(() => { expect(alert).toBeVisible(); });
    expect(missing.defaultPrevented).toBe(true);
  });

  it('offers to retry after a page failed to load', () => {
    const retry = vi.spyOn(list, 'retry');
    const alert = ctx.container.querySelector<HTMLElement>('[role="alert"]')!;
    fire('turbo-virtual:error');
    expect(alert).toBeVisible();
    button('Retry').click();
    expect(alert).not.toBeVisible();
    expect(retry).toHaveBeenCalled();
  });
});
