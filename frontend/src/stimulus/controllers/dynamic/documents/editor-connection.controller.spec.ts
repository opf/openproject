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
import EditorConnectionController from './editor-connection.controller';

describe('EditorConnectionController', () => {
  let ctx:StimulusTestContext;

  const dispatch = (type:string, detail?:{ reason:string }) => {
    window.dispatchEvent(new CustomEvent(type, { detail }));
  };

  const isHidden = (name:string) => ctx.container.querySelector<HTMLElement>(`[data-test="${name}"]`)!.hidden;

  beforeEach(async () => {
    ctx = await setupStimulusTest({ controllers: { 'documents--editor-connection': EditorConnectionController } });
    await ctx.mount(`
      <div
        data-controller="documents--editor-connection"
        data-action="documents:editor-blocked@window->documents--editor-connection#showBlocked documents:connection-recovery@window->documents--editor-connection#showEditor"
      >
        <div data-test="error" data-documents--editor-connection-target="error" hidden></div>
        <div data-test="session-ended" data-documents--editor-connection-target="sessionEnded" hidden></div>
        <div data-test="editor" data-documents--editor-connection-target="editor"></div>
      </div>
    `);
  });

  afterEach(() => {
    ctx.dispose();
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
});
