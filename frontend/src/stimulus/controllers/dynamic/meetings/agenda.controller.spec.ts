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

import * as Turbo from '@hotwired/turbo';
import { waitFor } from '@testing-library/dom';
import { OpenProject } from 'core-app/core/setup/globals/openproject';
import { setupStimulusTest, type StimulusTestContext } from 'core-stimulus/test-helpers';
import AgendaController from './agenda.controller';

class StubCollapsibleHeader extends HTMLElement {
  get collapsed():boolean {
    return this.hasAttribute('data-collapsed');
  }

  set collapsed(value:boolean) {
    this.toggleAttribute('data-collapsed', value);
  }
}

if (!customElements.get('collapsible-header')) {
  customElements.define('collapsible-header', StubCollapsibleHeader);
}

describe('Meetings agenda controller', () => {
  let ctx:StimulusTestContext;

  beforeEach(async () => {
    ctx = await setupStimulusTest({ controllers: { 'meetings--agenda': AgendaController } });
  });

  afterEach(() => {
    ctx.dispose();
  });

  const showRow = (id:string, title:string) => `
    <li id="item-${id}"><div id="show-${id}" data-test="content">${title}</div></li>`;

  const editRow = (id:string) => `
    <li id="item-${id}">
      <div><input type="text" aria-label="Title ${id}"></div>
    </li>`;

  async function mountAgenda(rows:string, extra = '') {
    await ctx.mount(`
      <div data-controller="meetings--agenda"
           data-action="sortable-lists:before-move->meetings--agenda#confirmMove op-dispatched:meetings:agenda-reconciled@document->meetings--agenda#resetAfterReconcile op-dispatched:meetings:section-renamed@document->meetings--agenda#renameSection">
        <ul id="agenda-list">${rows}</ul>
        ${extra}
      </div>
    `);
  }

  async function morph(target:string, html:string) {
    Turbo.renderStreamMessage(`
      <turbo-stream action="update" method="morph" target="${target}">
        <template>${html}<span data-rendered></span></template>
      </turbo-stream>
    `);
    await waitFor(() => expect(ctx.container.querySelector(`#${target} > [data-rendered]`)).not.toBeNull());
  }

  const rowIds = () => Array.from(ctx.container.querySelectorAll('#agenda-list > li')).map((row) => row.id);

  describe('confirming a move', () => {
    const requestMove = () => {
      const event = new CustomEvent('sortable-lists:before-move', { cancelable: true, bubbles: true });
      ctx.container.querySelector('#agenda-list')!.dispatchEvent(event);
      return event;
    };

    let originalOpenProject:OpenProject;

    beforeEach(() => {
      originalOpenProject = window.OpenProject;
      window.OpenProject = new OpenProject();
    });

    afterEach(() => {
      vi.restoreAllMocks();
      window.OpenProject = originalOpenProject;
    });

    it('moves without asking when nothing is unsaved', async () => {
      const confirm = vi.spyOn(window, 'confirm');
      await mountAgenda(editRow('1'));

      expect(requestMove().defaultPrevented).toBe(false);
      expect(confirm).not.toHaveBeenCalled();
    });

    it('abandons the move when the user keeps unsaved input', async () => {
      vi.spyOn(window, 'confirm').mockReturnValue(false);
      await mountAgenda(editRow('1'));
      ctx.screen.getByRole<HTMLInputElement>('textbox', { name: 'Title 1' }).value = 'typed';

      expect(requestMove().defaultPrevented).toBe(true);
    });

    it('asks about unsaved input elsewhere on the meeting page, such as the header', async () => {
      const confirm = vi.spyOn(window, 'confirm').mockReturnValue(false);
      await ctx.mount(`
        <div data-controller="meetings--submit">
          <header><input type="text" aria-label="Meeting title" value="Weekly"></header>
          <div data-controller="meetings--agenda" data-action="sortable-lists:before-move->meetings--agenda#confirmMove">
            <ul id="agenda-list">${showRow('1', 'First')}</ul>
          </div>
        </div>
      `);
      ctx.screen.getByRole<HTMLInputElement>('textbox', { name: 'Meeting title' }).value = 'Weekly sync';

      expect(requestMove().defaultPrevented).toBe(true);
      expect(confirm).toHaveBeenCalledOnce();
    });

    const reconcile = () => document.dispatchEvent(new CustomEvent('op-dispatched:meetings:agenda-reconciled'));

    it('moves once the user discards unsaved input, and resets the page once the server reconciled', async () => {
      vi.spyOn(window, 'confirm').mockReturnValue(true);
      await mountAgenda(editRow('1'));
      window.OpenProject.pageState = 'edited';

      expect(requestMove().defaultPrevented).toBe(false);
      expect(window.OpenProject.pageState).toBe('edited');

      reconcile();
      expect(window.OpenProject.pageState).toBe('pristine');
    });

    it('keeps the page edited when a reconciliation follows no confirmed discard', async () => {
      await mountAgenda(editRow('1'));
      window.OpenProject.pageState = 'edited';

      reconcile();

      expect(window.OpenProject.pageState).toBe('edited');
    });
  });

  describe('morphing the agenda', () => {
    it('takes the server order and closes an open editor the server renders in show state', async () => {
      await mountAgenda(showRow('1', 'First') + editRow('2'));

      await morph('agenda-list', `${showRow('2', 'Second')}${showRow('1', 'First')}`);

      expect(rowIds()).toEqual(['item-2', 'item-1']);
      expect(ctx.screen.queryByRole('textbox', { name: 'Title 2' })).toBeNull();
      expect(ctx.container.querySelector('#show-2')).toHaveTextContent('Second');
    });
  });

  describe('renaming a section', () => {
    const section = (id:string, title:string) => `
      <div data-sortable-lists--item-type-value="meeting_section" data-sortable-lists--item-id-value="${id}"
           data-sortable-lists--item-label-value="${title}">
        <ul data-sortable-lists--list-type-value="meeting_agenda_item" data-sortable-lists--list-id-value="${id}"
            data-sortable-lists--list-name-value="${title}"></ul>
      </div>`;

    const rename = (detail:unknown) => document.dispatchEvent(
      new CustomEvent('op-dispatched:meetings:section-renamed', { detail }),
    );

    const names = (id:string) => {
      const item = ctx.container.querySelector(`[data-sortable-lists--item-id-value="${id}"]`)!;
      const list = ctx.container.querySelector(`[data-sortable-lists--list-id-value="${id}"]`)!;
      return [item.getAttribute('data-sortable-lists--item-label-value'), list.getAttribute('data-sortable-lists--list-name-value')];
    };

    it('names the renamed section and its item list by the new title, leaving other sections alone', async () => {
      await mountAgenda('', section('1', 'Untitled') + section('2', 'Other'));

      rename({ id: '1', title: 'Decisions' });

      expect(names('1')).toEqual(['Decisions', 'Decisions']);
      expect(names('2')).toEqual(['Other', 'Other']);
    });

    it('ignores a rename without an id and a title', async () => {
      await mountAgenda('', section('1', 'Untitled'));

      rename({ id: 1, title: 'Decisions' });
      rename(null);

      expect(names('1')).toEqual(['Untitled', 'Untitled']);
    });
  });

  describe('action menu readiness', () => {
    it('keeps a morphed action menu marked ready', async () => {
      await mountAgenda('<li id="item-1"><action-menu id="menu-1" data-ready="true"><button type="button">Actions</button></action-menu></li>');

      await morph('agenda-list', '<li id="item-1"><action-menu id="menu-1"><button type="button">Actions</button></action-menu></li>');

      expect(ctx.container.querySelector('#menu-1')).toHaveAttribute('data-ready', 'true');
    });

    it('lets other attributes the server drops go', async () => {
      await mountAgenda('<li id="item-1" data-stale="true"><span>First</span></li>');

      await morph('agenda-list', '<li id="item-1"><span>First</span></li>');

      expect(ctx.container.querySelector('#item-1')).not.toHaveAttribute('data-stale');
    });
  });

  describe('collapsible state', () => {
    const backlog = (state:string, count:number) => `
      <div id="backlog">
        <collapsible-header id="backlog-header" ${state}><span data-count>${count}</span></collapsible-header>
      </div>`;

    it('keeps the collapsed state the user chose when the server renders another', async () => {
      await mountAgenda('', backlog('', 1));
      const header = ctx.container.querySelector<StubCollapsibleHeader>('collapsible-header')!;
      header.collapsed = true;

      await morph('backlog', '<collapsible-header id="backlog-header"><span data-count>2</span></collapsible-header>');

      expect(header.collapsed).toBe(true);
      expect(header).toHaveTextContent('2');
    });

    it('keeps an expanded state the user chose over a collapsed render', async () => {
      await mountAgenda('', backlog('data-collapsed', 1));
      const header = ctx.container.querySelector<StubCollapsibleHeader>('collapsible-header')!;
      header.collapsed = false;

      await morph('backlog', '<collapsible-header id="backlog-header" data-collapsed><span data-count>2</span></collapsible-header>');

      expect(header.collapsed).toBe(false);
    });
  });
});
