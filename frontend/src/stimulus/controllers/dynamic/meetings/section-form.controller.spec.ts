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
import type SectionFormControllerType from './section-form.controller';

describe('Meeting section form controller', () => {
  let ctx:StimulusTestContext;
  let SectionFormController:typeof SectionFormControllerType;

  beforeAll(async () => {
    ({ default: SectionFormController } = await import('./section-form.controller'));
  });

  beforeEach(async () => {
    ctx = await setupStimulusTest({
      controllers: { 'meetings--section-form': SectionFormController },
    });
  });

  afterEach(() => {
    ctx.dispose();
  });

  async function renderForm() {
    await ctx.mount(`
      <div data-controller="meetings--section-form">
        <input type="text" name="meeting_section[title]" value="Intro">
        <input type="text" name="other">
      </div>
    `);
    return {
      form: ctx.container.querySelector('[data-controller="meetings--section-form"]')!,
      title: ctx.container.querySelector<HTMLInputElement>('input[name="meeting_section[title]"]')!,
      other: ctx.container.querySelector<HTMLInputElement>('input[name="other"]')!,
    };
  }

  it('focuses the title input', async () => {
    const { title } = await renderForm();

    expect(title).toHaveFocus();
  });

  it('leaves the focus alone when the form is moved and reconnects', async () => {
    const { form, other } = await renderForm();
    const newParent = document.createElement('div');
    ctx.container.appendChild(newParent);

    newParent.appendChild(form);
    other.focus();
    await ctx.nextFrame();

    expect(other).toHaveFocus();
  });
});
