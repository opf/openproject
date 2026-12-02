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

import { LiveRegionElement } from '@primer/live-region-element';
import type { MockInstance } from 'vitest';
import { setupStimulusTest, type StimulusTestContext } from 'core-stimulus/test-helpers';
import { LIVE_REGION_ANNOUNCEMENT_DELAY } from '../../flash.controller';
import EditorConnectionController from './editor-connection.controller';

describe('EditorConnectionController', () => {
  let ctx:StimulusTestContext;
  let announceSpy:MockInstance<typeof LiveRegionElement.prototype.announce>;

  const dispatch = (type:string, detail?:{ reason:string }) => {
    window.dispatchEvent(new CustomEvent(type, { detail }));
  };

  const isHidden = (name:string) => ctx.container.querySelector<HTMLElement>(`[data-test="${name}"]`)!.hidden;

  const notice = (name:string) => ctx.container.querySelector<HTMLElement>(`[data-test="${name}"]`)!;

  beforeEach(async () => {
    document.body.appendChild(document.createElement('live-region'));
    announceSpy = vi.spyOn(LiveRegionElement.prototype, 'announce');
    ctx = await setupStimulusTest({ controllers: { 'documents--editor-connection': EditorConnectionController } });
    await ctx.mount(`
      <div
        data-controller="documents--editor-connection"
        data-action="documents:editor-blocked@window->documents--editor-connection#showBlocked documents:connection-recovery@window->documents--editor-connection#showEditor"
      >
        <div data-test="error" data-documents--editor-connection-target="error" hidden>
          Server unreachable.
          <a href="/documents/1">Try again</a>
        </div>
        <div data-test="session-ended" data-documents--editor-connection-target="sessionEnded" hidden>
          Session   has ended.
          <a href="/login">Log in</a>
        </div>
        <div data-test="editor" data-documents--editor-connection-target="editor">
          <div data-test="editor-host"></div>
        </div>
        <button data-test="outside">Outside</button>
      </div>
    `);
  });

  afterEach(() => {
    ctx.dispose();
    document.body.querySelector('live-region')?.remove();
    vi.useRealTimers();
    vi.restoreAllMocks();
  });

  it('hides the editor and shows the connection error when the server is unavailable', () => {
    dispatch('documents:editor-blocked', { reason: 'unavailable' });

    expect(isHidden('error')).toBe(false);
    expect(isHidden('session-ended')).toBe(true);
    expect(isHidden('editor')).toBe(true);
  });

  it('hides the editor and shows the session ended notice when the session has ended', () => {
    dispatch('documents:editor-blocked', { reason: 'session_ended' });

    expect(isHidden('error')).toBe(true);
    expect(isHidden('session-ended')).toBe(false);
    expect(isHidden('editor')).toBe(true);
  });

  it('replaces the connection error with the session ended notice when the session ends later', () => {
    dispatch('documents:editor-blocked', { reason: 'unavailable' });
    dispatch('documents:editor-blocked', { reason: 'session_ended' });

    expect(isHidden('error')).toBe(true);
    expect(isHidden('session-ended')).toBe(false);
  });

  it('keeps the session ended notice when a later block reports an unavailable server', () => {
    dispatch('documents:editor-blocked', { reason: 'session_ended' });
    dispatch('documents:editor-blocked', { reason: 'unavailable' });

    expect(isHidden('session-ended')).toBe(false);
    expect(isHidden('error')).toBe(true);
    expect(isHidden('editor')).toBe(true);
  });

  it('shows the connection error when the blocked event carries no reason', () => {
    dispatch('documents:editor-blocked');

    expect(isHidden('error')).toBe(false);
    expect(isHidden('session-ended')).toBe(true);
    expect(isHidden('editor')).toBe(true);
  });

  it('brings the editor back when the connection recovers from an unavailable server', () => {
    dispatch('documents:editor-blocked', { reason: 'unavailable' });
    dispatch('documents:connection-recovery');

    expect(isHidden('error')).toBe(true);
    expect(isHidden('editor')).toBe(false);
  });

  it('keeps the editor blocked when a recovery event arrives after the session has ended', () => {
    dispatch('documents:editor-blocked', { reason: 'session_ended' });
    dispatch('documents:connection-recovery');

    expect(isHidden('session-ended')).toBe(false);
    expect(isHidden('editor')).toBe(true);
  });

  describe('announcements and focus', () => {
    const fakeTimers = () => vi.useFakeTimers({ toFake: ['setTimeout', 'clearTimeout'] });

    const assertive = (from:HTMLElement) => expect.objectContaining({ politeness: 'assertive', from });

    it('announces the connection error text when the server is unavailable', async () => {
      dispatch('documents:editor-blocked', { reason: 'unavailable' });

      await vi.waitFor(() => expect(announceSpy).toHaveBeenCalledWith('Server unreachable. Try again', assertive(notice('error'))));
    });

    it('announces the session ended text when the session has ended', async () => {
      dispatch('documents:editor-blocked', { reason: 'session_ended' });

      await vi.waitFor(() => expect(announceSpy).toHaveBeenCalledWith('Session has ended. Log in', assertive(notice('session-ended'))));
    });

    it('announces once when the same notice is already shown', () => {
      fakeTimers();

      dispatch('documents:editor-blocked', { reason: 'unavailable' });
      vi.advanceTimersByTime(LIVE_REGION_ANNOUNCEMENT_DELAY);
      dispatch('documents:editor-blocked', { reason: 'unavailable' });
      vi.advanceTimersByTime(LIVE_REGION_ANNOUNCEMENT_DELAY);

      expect(announceSpy).toHaveBeenCalledTimes(1);
    });

    it('announces nothing when the editor returns before the announcement is due', () => {
      fakeTimers();

      dispatch('documents:editor-blocked', { reason: 'unavailable' });
      dispatch('documents:connection-recovery');
      vi.advanceTimersByTime(LIVE_REGION_ANNOUNCEMENT_DELAY);

      expect(announceSpy).not.toHaveBeenCalled();
    });

    it('announces again when the editor is blocked again after a recovery', () => {
      fakeTimers();

      dispatch('documents:editor-blocked', { reason: 'unavailable' });
      vi.advanceTimersByTime(LIVE_REGION_ANNOUNCEMENT_DELAY);
      dispatch('documents:connection-recovery');
      dispatch('documents:editor-blocked', { reason: 'unavailable' });
      vi.advanceTimersByTime(LIVE_REGION_ANNOUNCEMENT_DELAY);

      expect(announceSpy).toHaveBeenCalledTimes(2);
    });

    it('moves focus to the notice link when focus was inside the editor shadow root', () => {
      const host = notice('editor-host');
      const inner = host.attachShadow({ mode: 'open' });
      const input = document.createElement('div');
      input.tabIndex = 0;
      inner.appendChild(input);
      input.focus();

      expect(document.activeElement).toBe(host);

      dispatch('documents:editor-blocked', { reason: 'session_ended' });

      expect(document.activeElement).toBe(notice('session-ended').querySelector('a'));
    });

    it('leaves focus where it is when focus was outside the editor', () => {
      notice('outside').focus();

      dispatch('documents:editor-blocked', { reason: 'session_ended' });

      expect(document.activeElement).toBe(notice('outside'));
    });
  });
});
