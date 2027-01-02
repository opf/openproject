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

import { Controller, type ActionEvent } from '@hotwired/stimulus';
import { MainMenuNavigationService } from 'core-app/core/main-menu/main-menu-navigation.service';
import type { OpenProjectPluginContext } from 'core-app/features/plugins/plugin-context';
import { useAngularServices } from 'core-stimulus/mixins/use-angular-services';

export default class MainMenuController extends Controller {
  static targets = [
    'sidebar',
    'root',
    'panel',
  ];

  declare readonly sidebarTarget:HTMLElement;
  declare readonly rootTarget:HTMLElement;
  declare readonly panelTargets:HTMLElement[];
  declare readonly hasRootTarget:boolean;
  declare readonly hasSidebarTarget:boolean;

  declare pluginContext:Promise<OpenProjectPluginContext>;

  initialize() {
    // Must come first: markActive() below already reads this.pluginContext.
    useAngularServices(this);

    if (!this.hasRootTarget) return;

    const active = this.getActiveMenuName();
    if (active) {
      void this.markActive(active);
    }
  }

  connect() {
    if (this.hasRootTarget) {
      this.toggleSidebarHeader(this.rootTarget.hasAttribute('hidden'));
    }
  }

  descend({ params }:ActionEvent) {
    const { name } = params;
    if (typeof name !== 'string') return;

    const panel = this.panelFor(name);
    if (!panel) return;

    this.toggleSidebarHeader(true);
    this.rootTarget.hidden = true;
    panel.hidden = false;

    panel.querySelector<HTMLElement>('[data-action~="menus--main#ascend"]')?.focus();
    void this.markActive(name);
  }

  ascend(event:ActionEvent) {
    event.preventDefault();
    const { name } = event.params;
    if (typeof name !== 'string') return;

    const panel = this.panelFor(name);
    if (panel) panel.hidden = true;
    this.rootTarget.hidden = false;
    this.toggleSidebarHeader(false);

    this.rootTarget
      .querySelector<HTMLElement>(`[data-action~="menus--main#descend"][data-menus--main-name-param="${CSS.escape(name)}"]`)
      ?.focus();
  }

  private toggleSidebarHeader(hidden:boolean) {
    if (this.hasSidebarTarget) {
      this.sidebarTarget.classList.toggle('-hidden', hidden);
    }
  }

  private panelFor(name:string):HTMLElement|undefined {
    return this.panelTargets.find((panel) => panel.dataset.name === name);
  }

  private getActiveMenuName():string|undefined {
    const openPanel = this.panelTargets.find((panel) => !panel.hidden);
    if (openPanel) return openPanel.dataset.name;

    return this.rootTarget.querySelector<HTMLElement>('li[data-name]')?.dataset.name;
  }

  private async markActive(active:string) {
    const { injector } = await this.pluginContext;
    injector.get(MainMenuNavigationService).navigationEvents$.next(active);
  }
}
