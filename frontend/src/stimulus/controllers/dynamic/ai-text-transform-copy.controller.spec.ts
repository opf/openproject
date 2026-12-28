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

import AiTextTransformCopyController, { COPIED_DURATION } from './ai-text-transform-copy.controller';
import { setupStimulusTest, type StimulusTestContext } from 'core-stimulus/test-helpers';

describe('AiTextTransformCopyController', () => {
  let ctx:StimulusTestContext;

  const HTML = `
<style>.v-hidden { visibility: hidden; }</style>
<clipboard-copy role="button" tabindex="0" value="Generated text"
                data-controller="ai-text-transform-copy"
                data-action="clipboard-copy->ai-text-transform-copy#copied">
  <span data-ai-text-transform-copy-target="label">Copy</span>
  <span data-ai-text-transform-copy-target="copiedLabel" class="v-hidden">Copied</span>
</clipboard-copy>`;

  const button = () => ctx.screen.getByRole('button');
  const copy = () => button().dispatchEvent(new Event('clipboard-copy', { bubbles: true }));

  beforeEach(async () => {
    vi.useFakeTimers({ toFake: ['setTimeout', 'clearTimeout'] });
    ctx = await setupStimulusTest({ controllers: { 'ai-text-transform-copy': AiTextTransformCopyController } });
    await ctx.mount(HTML);
  });

  afterEach(() => {
    vi.useRealTimers();
    ctx.dispose();
  });

  it('shows the copied label after copying and keeps the focus on the button', () => {
    button().focus();
    copy();

    expect(button()).toHaveAccessibleName('Copied');
    expect(button()).toHaveFocus();
  });

  it('restores the label after a while', () => {
    copy();
    vi.advanceTimersByTime(COPIED_DURATION);

    expect(button()).toHaveAccessibleName('Copy');
  });

  it('keeps the copied label for the full duration after another copy', () => {
    copy();
    vi.advanceTimersByTime(COPIED_DURATION - 1);
    copy();
    vi.advanceTimersByTime(COPIED_DURATION - 1);

    expect(button()).toHaveAccessibleName('Copied');
  });

  it('clears the pending reset when the button is replaced', async () => {
    copy();
    button().remove();
    await ctx.nextFrame();

    expect(vi.getTimerCount()).toBe(0);
  });
});
