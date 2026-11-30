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
      <div data-meetings--agenda-target="editor"><input type="text" aria-label="Title ${id}"></div>
    </li>`;

  async function mountAgenda(rows:string, extra = '') {
    await ctx.mount(`
      <div data-controller="meetings--agenda"
           data-action="turbo:before-morph-element->meetings--agenda#beforeMorph turbo:before-morph-attribute->meetings--agenda#keepMenuReady turbo:morph-element->meetings--agenda#afterMorph">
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

  describe('morphing around open editors', () => {
    it('moves an open editor into the server order without touching it', async () => {
      await mountAgenda(showRow('1', 'First') + editRow('2') + showRow('3', 'Third'));
      const editor = ctx.screen.getByRole<HTMLInputElement>('textbox', { name: 'Title 2' });
      editor.value = 'typed';

      await morph('agenda-list', `${showRow('2', 'Second')}${showRow('1', 'First renamed')}${showRow('3', 'Third')}`);

      expect(rowIds()).toEqual(['item-2', 'item-1', 'item-3']);
      expect(ctx.screen.getByRole('textbox', { name: 'Title 2' })).toBe(editor);
      expect(editor).toHaveValue('typed');
      expect(ctx.container.querySelector('#show-2')).toBeNull();
      expect(ctx.container.querySelector('#show-1')).toHaveTextContent('First renamed');
    });

    it('keeps an open editor the server render does not contain', async () => {
      await mountAgenda(`${showRow('1', 'First')}<div id="relative-form"><div data-meetings--agenda-target="editor"><input type="text" aria-label="New item"></div></div>${showRow('2', 'Second')}`);

      await morph('agenda-list', `${showRow('2', 'Second')}${showRow('1', 'First')}`);

      expect(ctx.screen.getByRole('textbox', { name: 'New item' })).toBeInTheDocument();
      expect(ctx.container.querySelector('#item-1')).toHaveTextContent('First');
      expect(ctx.container.querySelector('#item-2')).toHaveTextContent('Second');
    });

    it('drops an open editor along with a record the server no longer renders', async () => {
      await mountAgenda(`
        ${showRow('1', 'First')}
        <li id="section-2" data-sortable-lists--item-id-value="2">
          <div id="new-item-2"><div data-meetings--agenda-target="editor"><input type="text" aria-label="New item"></div></div>
        </li>`);

      await morph('agenda-list', showRow('1', 'First'));

      expect(rowIds()).toEqual(['item-1']);
      expect(ctx.screen.queryByRole('textbox', { name: 'New item' })).toBeNull();
    });

    it('morphs rows without an open editor', async () => {
      await mountAgenda(showRow('1', 'First') + showRow('2', 'Second'));

      await morph('agenda-list', `${showRow('2', 'Second')}${showRow('1', 'First')}`);

      expect(rowIds()).toEqual(['item-2', 'item-1']);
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
