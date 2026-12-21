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
import ConnectionStatusController from './connection-status.controller';

describe('ConnectionStatusController', () => {
  let ctx:StimulusTestContext;

  const dispatch = (type:string, detail?:{ unsavedChanges:boolean }) => {
    window.dispatchEvent(new CustomEvent(type, { detail }));
  };

  const visible = () => Array.from(ctx.container.querySelectorAll<HTMLElement>('[data-test]'))
    .filter((element) => !element.hidden)
    .map((element) => element.dataset.test);

  beforeEach(async () => {
    ctx = await setupStimulusTest({ controllers: { 'documents--connection-status': ConnectionStatusController } });
    await ctx.mount(`
      <div
        data-controller="documents--connection-status"
        data-action="documents:connection-error@window->documents--connection-status#showOffline documents:unsaved-changes@window->documents--connection-status#updateUnsavedChanges documents:connection-recovery@window->documents--connection-status#showRecovered"
      >
        <div data-test="live" data-documents--connection-status-target="live"></div>
        <div data-test="offline" data-documents--connection-status-target="offline" hidden></div>
        <div data-test="unsaved-changes" data-documents--connection-status-target="unsavedChanges" hidden></div>
        <div data-test="recovered" data-documents--connection-status-target="recovered" hidden></div>
      </div>
    `);
  });

  afterEach(() => {
    ctx.dispose();
    vi.useRealTimers();
  });

  it('shows the offline message when the connection is lost', () => {
    dispatch('documents:connection-error');

    expect(visible()).toEqual(['offline']);
  });

  it('switches between the offline and the unsaved changes message while offline', () => {
    dispatch('documents:connection-error');

    dispatch('documents:unsaved-changes', { unsavedChanges: true });
    expect(visible()).toEqual(['unsaved-changes']);

    dispatch('documents:unsaved-changes', { unsavedChanges: false });
    expect(visible()).toEqual(['offline']);
  });

  it('shows the recovery and then the live status once back online', () => {
    dispatch('documents:connection-error');
    dispatch('documents:unsaved-changes', { unsavedChanges: true });

    vi.useFakeTimers();
    dispatch('documents:connection-recovery');
    expect(visible()).toEqual(['recovered']);

    vi.advanceTimersByTime(5000);
    expect(visible()).toEqual(['live']);
  });

  it('starts the next outage without the unsaved changes of the previous one', () => {
    dispatch('documents:connection-error');
    dispatch('documents:unsaved-changes', { unsavedChanges: true });
    dispatch('documents:connection-recovery');

    dispatch('documents:connection-error');

    expect(visible()).toEqual(['offline']);
  });
});
