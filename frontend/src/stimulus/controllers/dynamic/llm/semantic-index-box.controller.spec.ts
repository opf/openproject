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
import SemanticIndexBoxController from './semantic-index-box.controller';

describe('SemanticIndexBoxController', () => {
  let ctx:StimulusTestContext;

  function beforeMorphAttribute(target:Element, attributeName:string, mutationType = 'remove'):CustomEvent {
    const event = new CustomEvent('turbo:before-morph-attribute', {
      bubbles: true,
      cancelable: true,
      detail: { attributeName, mutationType },
    });
    target.dispatchEvent(event);
    return event;
  }

  beforeEach(async () => {
    ctx = await setupStimulusTest({ controllers: { 'llm--semantic-index-box': SemanticIndexBoxController } });
    await ctx.mount(`
      <div data-controller="llm--semantic-index-box">
        <action-menu data-ready="true">
          <anchored-position style="top: 10px; left: 20px;"></anchored-position>
        </action-menu>
        <div style="color: red;"></div>
      </div>
    `);
  });

  afterEach(() => {
    ctx.dispose();
  });

  it('keeps the position of an anchored overlay', () => {
    const overlay = ctx.container.querySelector('anchored-position')!;

    expect(beforeMorphAttribute(overlay, 'style').defaultPrevented).toBe(true);
  });

  it('keeps the ready marker of an action menu', () => {
    const menu = ctx.container.querySelector('action-menu')!;

    expect(beforeMorphAttribute(menu, 'data-ready').defaultPrevented).toBe(true);
  });

  it('lets other attributes of Primer elements morph', () => {
    const overlay = ctx.container.querySelector('anchored-position')!;

    expect(beforeMorphAttribute(overlay, 'class').defaultPrevented).toBe(false);
  });

  it('lets updates of the preserved attributes through', () => {
    const overlay = ctx.container.querySelector('anchored-position')!;

    expect(beforeMorphAttribute(overlay, 'style', 'updated').defaultPrevented).toBe(false);
  });

  it('lets the style of other elements morph', () => {
    const div = ctx.container.querySelector('div[style]')!;

    expect(beforeMorphAttribute(div, 'style').defaultPrevented).toBe(false);
  });
});
