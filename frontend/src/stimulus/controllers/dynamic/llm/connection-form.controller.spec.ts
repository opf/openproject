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

import { fireEvent } from '@testing-library/dom';
import { userEvent } from 'vitest/browser';

import ConnectionFormController from './connection-form.controller';
import { setupStimulusTest, type StimulusTestContext } from 'core-stimulus/test-helpers';

describe('ConnectionFormController', () => {
  let ctx:StimulusTestContext;

  beforeEach(async () => {
    ctx = await setupStimulusTest({
      controllers: { 'llm--connection-form': ConnectionFormController },
    });
  });

  afterEach(() => ctx.dispose());

  const footer = (saveAnyway:boolean) => `
    ${saveAnyway ? '<div role="alert" data-llm--connection-form-target="unverifiedWarning">The server refused.</div>' : ''}
    <input type="hidden" name="inference_provider[save_unverified]" value="${saveAnyway ? '1' : '0'}"
           data-llm--connection-form-target="saveUnverified">
    <button type="submit" data-llm--connection-form-target="submitButton">
      <span class="Button-label">${saveAnyway ? 'Save anyway' : 'Validate and save'}</span>
    </button>
  `;

  const form = (saveAnyway:boolean) => `
    <div data-controller="llm--connection-form" data-llm--connection-form-validate-label-value="Validate and save">
      <form>
        <label>Display name <input name="inference_provider[title]" value="Stored"></label>
        <div id="footer">${footer(saveAnyway)}</div>
      </form>
      <div hidden data-llm--connection-form-target="progressBanner">Contacting the LLM server…</div>
    </div>
  `;

  const submit = () => fireEvent.submit(ctx.screen.getByRole('button').closest('form')!);

  // What the Turbo Stream response does once the server has answered.
  const answerWithSaveAnyway = async () => {
    ctx.container.querySelector('#footer')!.innerHTML = footer(true);
    await ctx.nextFrame();
  };

  const flag = () => ctx.container.querySelector<HTMLInputElement>('input[name="inference_provider[save_unverified]"]');

  it('asks for a new check once a value changes after "Save anyway" was offered', async () => {
    await ctx.mount(form(true));

    await userEvent.type(ctx.screen.getByLabelText('Display name'), 'x');

    expect(flag()).toHaveValue('0');
    expect(ctx.screen.queryByRole('alert')).not.toBeInTheDocument();
    expect(ctx.screen.getByRole('button')).toHaveTextContent('Validate and save');
  });

  it('asks for a new check when a value changed while the server was being asked', async () => {
    await ctx.mount(form(false));

    submit();
    await userEvent.type(ctx.screen.getByLabelText('Display name'), 'x');
    await answerWithSaveAnyway();

    expect(flag()).toHaveValue('0');
    expect(ctx.screen.queryByRole('alert')).not.toBeInTheDocument();
    expect(ctx.screen.getByRole('button')).toHaveTextContent('Validate and save');
  });

  it('keeps "Save anyway" when nothing changed while the server was being asked', async () => {
    await ctx.mount(form(false));

    submit();
    await answerWithSaveAnyway();

    expect(flag()).toHaveValue('1');
    expect(ctx.screen.getByRole('alert')).toBeInTheDocument();
    expect(ctx.screen.getByRole('button')).toHaveTextContent('Save anyway');
  });
});
