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
import { OpenProject } from 'core-app/core/setup/globals/openproject';
import { UnsentChangesGuard } from './unsent-changes-guard.service';

const MESSAGE = 'Some of your changes have not reached the server yet.';

describe('UnsentChangesGuard', () => {
  let originalOpenProject:OpenProject;
  let unsent:boolean;
  let confirm:ReturnType<typeof vi.fn>;
  let guard:UnsentChangesGuard;

  const unload = () => {
    const event = new Event('beforeunload', { cancelable: true });
    window.dispatchEvent(event);
    return event;
  };

  const visit = () => {
    const event = new CustomEvent('turbo:before-visit', { detail: { url: 'http://example.com/home' }, cancelable: true });
    document.dispatchEvent(event);
    return event;
  };

  const startVisit = (action:string) => {
    document.dispatchEvent(new CustomEvent('turbo:visit', { detail: { url: 'http://example.com/home', action } }));
  };

  const render = () => {
    const event = new CustomEvent('turbo:before-render', { detail: {}, cancelable: true });
    document.dispatchEvent(event);
    return event;
  };

  beforeEach(() => {
    originalOpenProject = window.OpenProject;
    window.OpenProject = new OpenProject();
    unsent = true;
    confirm = vi.fn().mockReturnValue(false);
    vi.stubGlobal('confirm', confirm);
    guard = new UnsentChangesGuard(() => unsent, () => MESSAGE);
  });

  afterEach(() => {
    guard.destroy();
    window.OpenProject = originalOpenProject;
    vi.unstubAllGlobals();
  });

  describe('when the page is unloaded', () => {
    it('asks the browser to confirm while changes are unsent', () => {
      const event = unload();

      expect(event.defaultPrevented).toBe(true);
    });

    it('lets the page go once every change is sent', () => {
      unsent = false;

      expect(unload().defaultPrevented).toBe(false);
    });

    it('lets the page go when a form was submitted', () => {
      window.OpenProject.pageState = 'submitted';

      expect(unload().defaultPrevented).toBe(false);
    });

    it('does not ask again after the user confirmed leaving through the application', () => {
      confirm.mockReturnValue(true);
      visit();

      expect(unload().defaultPrevented).toBe(false);
    });

    it('asks again when the confirmed navigation stayed on the page', () => {
      confirm.mockReturnValue(true);
      visit();
      document.dispatchEvent(new Event('turbo:load'));

      expect(unload().defaultPrevented).toBe(true);
    });
  });

  describe('when navigating within the application', () => {
    it('stays on the page when the user cancels', () => {
      const event = visit();

      expect(confirm).toHaveBeenCalledWith(MESSAGE);
      expect(event.defaultPrevented).toBe(true);
    });

    it('leaves when the user confirms', () => {
      confirm.mockReturnValue(true);

      expect(visit().defaultPrevented).toBe(false);
    });

    it('does not ask once every change is sent', () => {
      unsent = false;

      expect(visit().defaultPrevented).toBe(false);
      expect(confirm).not.toHaveBeenCalled();
    });
  });

  describe('when going back or forward in the history', () => {
    it('keeps the page when the user cancels', () => {
      startVisit('restore');
      const event = render();

      expect(confirm).toHaveBeenCalledWith(MESSAGE);
      expect(event.defaultPrevented).toBe(true);
    });

    it('does not ask again for a visit that was already confirmed', () => {
      confirm.mockReturnValue(true);
      visit();
      startVisit('advance');
      confirm.mockClear();

      expect(render().defaultPrevented).toBe(false);
      expect(confirm).not.toHaveBeenCalled();
    });
  });

  describe('when destroyed', () => {
    it('no longer interferes with leaving', () => {
      guard.destroy();

      expect(unload().defaultPrevented).toBe(false);
      expect(visit().defaultPrevented).toBe(false);
      expect(confirm).not.toHaveBeenCalled();
    });
  });
});
