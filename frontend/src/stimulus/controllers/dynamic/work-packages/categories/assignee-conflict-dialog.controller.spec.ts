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
import type { DialogCloseDetail } from 'core-turbo/dialog-stream-action';
import type { CategoryAssigneeConflictResolution } from 'core-common/category-assignee-conflict';

const IDENTIFIER = 'work-packages--categories--assignee-conflict-dialog';

describe('Category assignee conflict dialog controller', () => {
  let ctx:StimulusTestContext;
  let resolutions:CategoryAssigneeConflictResolution[];
  const record = (event:CustomEvent<CategoryAssigneeConflictResolution>) => resolutions.push(event.detail);

  beforeAll(async () => {
    const { default: Controller } = await import('./assignee-conflict-dialog.controller');
    ctx = await setupStimulusTest({ controllers: { [IDENTIFIER]: Controller } });
  });

  beforeEach(async () => {
    resolutions = [];
    document.addEventListener('op:category-assignee-conflict:resolved', record);

    await ctx.mount(`
      <dialog data-controller="${IDENTIFIER}">
        <form data-action="submit->${IDENTIFIER}#apply">
          <input type="radio" name="choice" value="keep">
          <input type="radio" name="choice" value="assign" checked data-${IDENTIFIER}-target="assignRadio">
          <select data-${IDENTIFIER}-target="assigneeSelect" data-action="change->${IDENTIFIER}#selectAssign">
            <option value="1" data-assignee-name="Alice">Alice (Alpha)</option>
            <option value="2" data-assignee-name="Bob">Bob (Beta)</option>
          </select>
        </form>
        <button type="submit" disabled data-${IDENTIFIER}-target="applyButton">Apply</button>
      </dialog>`);
  });

  afterEach(() => {
    document.removeEventListener('op:category-assignee-conflict:resolved', record);
    ctx.container.replaceChildren();
  });

  afterAll(() => ctx.dispose());

  const dialog = () => ctx.container.querySelector('dialog')!;
  const form = () => ctx.container.querySelector('form')!;
  const keepRadio = () => ctx.container.querySelector<HTMLInputElement>('input[value="keep"]')!;
  const select = () => ctx.container.querySelector('select')!;

  function dismiss() {
    document.dispatchEvent(new CustomEvent<DialogCloseDetail>('dialog:close', {
      detail: { dialog: dialog(), submitted: false },
    }));
  }

  it('enables the apply button once connected', () => {
    expect(ctx.container.querySelector<HTMLButtonElement>('button')!.disabled).toBe(false);
  });

  it('resolves with the chosen assignee on apply', () => {
    select().value = '2';
    select().dispatchEvent(new Event('change', { bubbles: true }));
    form().dispatchEvent(new SubmitEvent('submit', { bubbles: true, cancelable: true }));

    expect(resolutions).toEqual([{ action: 'assign', assigneeId: '2', assigneeName: 'Bob' }]);
  });

  it('resolves with keep on apply when keeping is chosen', () => {
    keepRadio().checked = true;
    form().dispatchEvent(new SubmitEvent('submit', { bubbles: true, cancelable: true }));

    expect(resolutions).toEqual([{ action: 'keep' }]);
  });

  it('resolves with keep when the dialog is dismissed', () => {
    dismiss();

    expect(resolutions).toEqual([{ action: 'keep' }]);
  });

  it('resolves only once when it is dismissed after applying', () => {
    form().dispatchEvent(new SubmitEvent('submit', { bubbles: true, cancelable: true }));
    dismiss();

    expect(resolutions).toHaveLength(1);
  });

  it('prevents the native form submission on apply', () => {
    const event = new SubmitEvent('submit', { bubbles: true, cancelable: true });
    form().dispatchEvent(event);

    expect(event.defaultPrevented).toBe(true);
  });

  it('resolves with keep when the dialog is removed unresolved', async () => {
    dialog().remove();

    await Promise.resolve();

    expect(resolutions).toEqual([{ action: 'keep' }]);
  });

  it('resolves only once when it is removed after applying', async () => {
    form().dispatchEvent(new SubmitEvent('submit', { bubbles: true, cancelable: true }));
    dialog().remove();
    await Promise.resolve();

    expect(resolutions).toHaveLength(1);
  });

  it('ignores the closing of a different dialog', () => {
    document.dispatchEvent(new CustomEvent<DialogCloseDetail>('dialog:close', {
      detail: { dialog: document.createElement('dialog'), submitted: false },
    }));

    expect(resolutions).toEqual([]);
  });

  it('resolves with keep when assigning is chosen without a selected assignee', () => {
    select().replaceChildren();
    form().dispatchEvent(new SubmitEvent('submit', { bubbles: true, cancelable: true }));

    expect(resolutions).toEqual([{ action: 'keep' }]);
  });

  it('checks the assign option when an assignee is picked', () => {
    keepRadio().checked = true;
    select().dispatchEvent(new Event('change', { bubbles: true }));

    expect(keepRadio().checked).toBe(false);
  });
});
