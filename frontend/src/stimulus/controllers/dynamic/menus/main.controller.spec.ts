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

import { fireEvent, screen, waitFor } from '@testing-library/dom';
import { vi, type Mock } from 'vitest';

import { setupStimulusTest, type StimulusTestContext, stubPendingPluginContext, stubPluginContext } from 'core-stimulus/test-helpers';
import type MainMenuControllerType from './main.controller';

describe('Main menu controller', () => {
  let ctx:StimulusTestContext;
  let MainMenuController:typeof MainMenuControllerType;
  let next:Mock;

  const pluginContext = () => ({
    injector: { get: () => ({ navigationEvents$: { next } }) },
  });

  beforeAll(async () => {
    ({ default: MainMenuController } = await import('./main.controller'));
  });

  beforeEach(async () => {
    next = vi.fn();
    stubPluginContext(pluginContext());

    ctx = await setupStimulusTest({
      controllers: { 'menus--main': MainMenuController },
    });
  });

  afterEach(() => {
    ctx.dispose();
    vi.restoreAllMocks();
  });

  async function renderMenu({ rootHidden = false, sidebarClass = '', withSidebar = true } = {}) {
    await ctx.mount(`
      <div data-controller="menus--main">
        ${withSidebar ? `<div class="${sidebarClass}" data-menus--main-target="sidebar"></div>` : ''}
        <div role="group" data-menus--main-target="root"${rootHidden ? ' hidden' : ''}>
          <ul>
            <li data-name="overview"><a href="/overview">Overview</a></li>
            <li data-name="wp">
              <a href="/wp">Work packages</a>
              <button type="button" data-action="menus--main#descend" data-menus--main-name-param="wp">Open Work packages sub-menu</button>
            </li>
            <li data-name="boards">
              <a href="/boards">Boards</a>
              <button type="button" data-action="menus--main#descend" data-menus--main-name-param="boards">Open Boards sub-menu</button>
            </li>
          </ul>
        </div>
        <section data-menus--main-target="panel" data-name="wp"${rootHidden ? '' : ' hidden'}>
          <button type="button" data-action="menus--main#ascend" data-menus--main-name-param="wp">Go back one menu level</button>
          <a href="/wp">Work packages</a>
        </section>
        <section data-menus--main-target="panel" data-name="boards" hidden>
          <button type="button" data-action="menus--main#ascend" data-menus--main-name-param="boards">Go back one menu level</button>
          <a href="/boards">Boards</a>
        </section>
      </div>
    `);
    return ctx.getController<MainMenuControllerType>('menus--main');
  }

  const sidebar = () => ctx.container.querySelector<HTMLElement>('[data-menus--main-target="sidebar"]')!;
  const root = () => ctx.container.querySelector<HTMLElement>('[data-menus--main-target="root"]')!;
  const panel = (name:string) => ctx.container.querySelector<HTMLElement>(`section[data-name="${name}"]`)!;
  const button = (name:string) => screen.getByRole('button', { name, hidden: true });

  it('exposes the full plugin context as a promise', async () => {
    const controller = await renderMenu();

    await expect(controller.pluginContext).resolves.toMatchObject({
      injector: expect.anything() as unknown,
    });
  });

  it('publishes the active menu entry on initialize', async () => {
    await renderMenu();

    await waitFor(() => {
      expect(next).toHaveBeenCalledWith('overview');
    });
  });

  it('publishes nothing when disconnected before the context resolves', async () => {
    const resolveContext = stubPendingPluginContext();

    await renderMenu();
    const root = ctx.container.querySelector('[data-controller="menus--main"]')!;

    root.remove();
    await ctx.nextFrame();

    resolveContext(pluginContext());
    await ctx.nextFrame();

    expect(next).not.toHaveBeenCalled();
  });

  it('hides the sidebar header and publishes the open panel on initialize', async () => {
    await renderMenu({ rootHidden: true });

    expect(sidebar()).toHaveClass('-hidden');
    await waitFor(() => {
      expect(next).toHaveBeenCalledWith('wp');
    });
  });

  it('shows the sidebar header again when a restored page has the root list open', async () => {
    await renderMenu({ sidebarClass: '-hidden' });

    expect(sidebar()).not.toHaveClass('-hidden');
  });

  it('descends into the named panel', async () => {
    await renderMenu();
    await waitFor(() => expect(next).toHaveBeenCalledWith('overview'));

    fireEvent.click(button('Open Work packages sub-menu'));

    expect(root()).toHaveAttribute('hidden');
    expect(panel('wp')).not.toHaveAttribute('hidden');
    expect(panel('boards')).toHaveAttribute('hidden');
    expect(sidebar()).toHaveClass('-hidden');
    expect(panel('wp').querySelector('[data-action~="menus--main#ascend"]')).toHaveFocus();
    await waitFor(() => expect(next).toHaveBeenLastCalledWith('wp'));
  });

  it('ascends back to the root and restores focus to the descend button', async () => {
    await renderMenu();
    fireEvent.click(button('Open Work packages sub-menu'));

    const ascend = panel('wp').querySelector<HTMLElement>('[data-action~="menus--main#ascend"]')!;
    const event = new MouseEvent('click', { bubbles: true, cancelable: true });
    ascend.dispatchEvent(event);

    expect(event.defaultPrevented).toBe(true);
    expect(panel('wp')).toHaveAttribute('hidden');
    expect(root()).not.toHaveAttribute('hidden');
    expect(sidebar()).not.toHaveClass('-hidden');
    expect(button('Open Work packages sub-menu')).toHaveFocus();
  });

  it('ignores a descend for an unknown panel', async () => {
    await renderMenu();
    const unknown = document.createElement('button');
    unknown.dataset.action = 'menus--main#descend';
    unknown.setAttribute('data-menus--main-name-param', 'missing');
    root().appendChild(unknown);
    await ctx.nextFrame();

    fireEvent.click(unknown);

    expect(root()).not.toHaveAttribute('hidden');
    expect(sidebar()).not.toHaveClass('-hidden');
  });

  it('descends and ascends in a layout without a sidebar header', async () => {
    await renderMenu({ withSidebar: false });

    fireEvent.click(button('Open Work packages sub-menu'));
    expect(panel('wp')).not.toHaveAttribute('hidden');

    fireEvent.click(panel('wp').querySelector<HTMLElement>('[data-action~="menus--main#ascend"]')!);
    expect(root()).not.toHaveAttribute('hidden');
    expect(button('Open Work packages sub-menu')).toHaveFocus();
  });
});
