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

import { vi } from 'vitest';
import { Controller } from '@hotwired/stimulus';

import { setupStimulusTest, type StimulusTestContext } from 'core-stimulus/test-helpers';
import type EditorControllerType from './editor.controller';

class StubIndexController extends Controller {
  workPackageIdValue = 1;
  userIdValue = 2;
}

describe('Activities tab editor controller', () => {
  let ctx:StimulusTestContext;
  let EditorController:typeof EditorControllerType;

  beforeAll(async () => {
    ({ default: EditorController } = await import('./editor.controller'));
  });

  beforeEach(async () => {
    ctx = await setupStimulusTest({
      controllers: {
        'work-packages--activities-tab--index': StubIndexController,
        'work-packages--activities-tab--editor': EditorController,
      },
    });
  });

  afterEach(() => {
    ctx.dispose();
  });

  async function renderEditor() {
    await ctx.mount(`
      <div id="work-packages--activities-tab--index"
           data-controller="work-packages--activities-tab--index">
        <div data-controller="work-packages--activities-tab--editor">
          <div class="ck-editor__editable_inline"></div>
        </div>
      </div>
    `);

    const enableReadOnlyMode = vi.fn();
    const editable = ctx.container.querySelector('.ck-editor__editable_inline')!;
    Object.assign(editable, { ckeditorInstance: { enableReadOnlyMode, getData: () => '' } });

    return {
      editor: ctx.container.querySelector('[data-controller~="work-packages--activities-tab--editor"]')!,
      enableReadOnlyMode,
    };
  }

  it('still locks the editor on submit after the element is moved and reconnects', async () => {
    const { editor, enableReadOnlyMode } = await renderEditor();
    const newParent = document.createElement('div');
    editor.parentElement!.appendChild(newParent);

    newParent.appendChild(editor);
    await ctx.nextFrame();
    editor.dispatchEvent(new CustomEvent('turbo:submit-start'));

    expect(enableReadOnlyMode).toHaveBeenCalled();
  });
});
