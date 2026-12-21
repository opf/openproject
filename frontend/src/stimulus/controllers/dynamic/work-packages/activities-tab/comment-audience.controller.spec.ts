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

import { Controller } from '@hotwired/stimulus';

import { setupStimulusTest, type StimulusTestContext } from 'core-stimulus/test-helpers';
import type CommentAudienceControllerType from './comment-audience.controller';
import { ViewPortServiceInterface } from './services/view-port-service';

const IDENTIFIER = 'work-packages--activities-tab--comment-audience';
const STORAGE_KEY = 'work-package-1-comment-audience';

class StubIndexController extends Controller {
  workPackageIdValue = 1;

  viewPortService:ViewPortServiceInterface = {
    scrollableContainer: null,
    isMobile: () => false,
    isWithinNotificationCenter: () => false,
    isWithinSplitScreen: () => false,
    isJournalsContainerScrolledToBottom: () => false,
    anchorScrollOffset: () => 0,
  };
}

// The editor stays empty, so switching audiences never asks for confirmation.
class StubEditorController extends Controller {
  ckEditorInstance = undefined;
}

describe('Activities tab comment audience controller', () => {
  let ctx:StimulusTestContext;
  let CommentAudienceController:typeof CommentAudienceControllerType;
  let originalOpenProject:typeof window.OpenProject;

  beforeAll(async () => {
    ({ default: CommentAudienceController } = await import('./comment-audience.controller'));
  });

  beforeEach(async () => {
    localStorage.clear();
    originalOpenProject = window.OpenProject;
    window.OpenProject = {
      guardedLocalStorage: (key:string, value?:string) => {
        if (value === undefined) return localStorage.getItem(key) ?? undefined;
        localStorage.setItem(key, value);
        return undefined;
      },
    } as unknown as typeof window.OpenProject;

    ctx = await setupStimulusTest({
      controllers: {
        'work-packages--activities-tab--index': StubIndexController,
        'work-packages--activities-tab--editor': StubEditorController,
        [IDENTIFIER]: CommentAudienceController,
      },
    });

    // Stands in for Primer's action menu: checks the clicked item and reports it.
    ctx.container.addEventListener('click', (event) => {
      const item = (event.target as Element).closest<HTMLElement>('[role="menuitemradio"]');
      if (!item) return;

      item.parentElement!.querySelectorAll('[role="menuitemradio"]').forEach((other) => {
        other.setAttribute('aria-checked', String(other === item));
      });
      item.dispatchEvent(new CustomEvent('itemActivated', { bubbles: true }));
    });
  });

  afterEach(() => {
    ctx.dispose();
    window.OpenProject = originalOpenProject;
    localStorage.clear();
  });

  function audienceItem(audience:string, internal:boolean, icon:string, highlightClass = ''):string {
    return `
      <button role="menuitemradio" aria-checked="${audience === 'regular'}" data-audience="${audience}"
              data-internal="${internal}" data-highlight-class="${highlightClass}">
        <svg data-${IDENTIFIER}-target="audienceIcon" data-icon="${icon}"></svg>
      </button>
    `;
  }

  async function renderCommentForm() {
    await ctx.mount(`
      <div id="work-packages--activities-tab--index" data-controller="work-packages--activities-tab--index">
        <div id="editor" data-controller="work-packages--activities-tab--editor"></div>
        <div id="comment-form"
             data-controller="${IDENTIFIER}"
             data-${IDENTIFIER}-target="formContainer"
             data-${IDENTIFIER}-hidden-class="d-none"
             data-${IDENTIFIER}-work-packages--activities-tab--editor-outlet="#editor">
          <div data-${IDENTIFIER}-target="audienceMenu" data-action="itemActivated->${IDENTIFIER}#updateAudience">
            <button><svg data-${IDENTIFIER}-target="menuIcon" data-icon="comment"></svg></button>
            ${audienceItem('regular', false, 'comment')}
            ${audienceItem('internal', true, 'lock', 'internal-highlight')}
            ${audienceItem('letter', false, 'mail', 'channel-highlight')}
            ${audienceItem('fax', false, 'device-desktop', 'channel-highlight')}
          </div>
          <div class="d-none" data-${IDENTIFIER}-target="details" data-audience="letter"></div>
        </div>
      </div>
    `);

    return ctx.container.querySelector<HTMLElement>('#comment-form')!;
  }

  function item(audience:string):HTMLElement {
    return ctx.container.querySelector<HTMLElement>(`[data-audience="${audience}"]`)!;
  }

  function selectedAudience():string|undefined {
    return ctx.container.querySelector<HTMLElement>('[aria-checked="true"]')?.dataset.audience;
  }

  describe('restoring the audience', () => {
    it('restores an internal comment once', async () => {
      localStorage.setItem(STORAGE_KEY, 'true');

      await renderCommentForm();

      expect(selectedAudience()).toBe('internal');
      expect(localStorage.getItem(STORAGE_KEY)).toBeNull();
    });

    it('never restores a reply', async () => {
      const form = await renderCommentForm();
      item('letter').click();

      form.remove();
      await ctx.nextFrame();
      expect(localStorage.getItem(STORAGE_KEY)).toBe('false');

      await renderCommentForm();
      expect(selectedAudience()).toBe('regular');
    });

    it('ignores and forgets a corrupt value', async () => {
      localStorage.setItem(STORAGE_KEY, '{');

      await renderCommentForm();

      expect(selectedAudience()).toBe('regular');
      expect(localStorage.getItem(STORAGE_KEY)).toBeNull();
    });
  });

  it('highlights the form for the selected audience only', async () => {
    const form = await renderCommentForm();

    item('letter').click();
    item('fax').click();
    expect(form.classList.contains('channel-highlight')).toBe(true);

    item('internal').click();
    expect(form.classList.contains('channel-highlight')).toBe(false);
    expect(form.classList.contains('internal-highlight')).toBe(true);

    item('regular').click();
    expect(form.classList.contains('internal-highlight')).toBe(false);
  });

  it('shows the icon of the selected audience on the menu button', async () => {
    await renderCommentForm();
    const menuIcon = () => ctx.container.querySelector<SVGElement>(`[data-${IDENTIFIER}-target="menuIcon"]`)!;

    item('internal').click();
    expect(menuIcon().dataset.icon).toBe('lock');

    item('letter').click();
    expect(menuIcon().dataset.icon).toBe('mail');
    expect(ctx.container.querySelectorAll(`[data-${IDENTIFIER}-target="audienceIcon"]`)).toHaveLength(4);
  });

  it('shows the details of the selected audience only', async () => {
    await renderCommentForm();
    const details = ctx.container.querySelector<HTMLElement>(`[data-${IDENTIFIER}-target="details"]`)!;

    item('letter').click();
    expect(details.classList.contains('d-none')).toBe(false);

    item('regular').click();
    expect(details.classList.contains('d-none')).toBe(true);
  });
});
