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
import { navigator } from '@hotwired/turbo';
import { OpenProject } from 'core-app/core/setup/globals/openproject';
import { UnsentChangesGuard } from './unsent-changes-guard.service';

const MESSAGE = 'Some of your changes have not reached the server yet.';

describe('UnsentChangesGuard', () => {
  let originalOpenProject:OpenProject;
  let unsent:boolean;
  let confirm:ReturnType<typeof vi.fn>;
  let guard:UnsentChangesGuard;
  let originalHistoryState:unknown;

  const unload = () => {
    const event = new Event('beforeunload', { cancelable: true });
    window.dispatchEvent(event);
    return event;
  };

  const visit = (url = 'http://example.com/home') => {
    const event = new CustomEvent('turbo:before-visit', { detail: { url }, cancelable: true });
    document.dispatchEvent(event);
    return event;
  };

  type TurboNavigator = typeof navigator & { currentVisit?:{ cancel:() => void } };

  const startVisit = () => {
    (navigator as TurboNavigator).currentVisit = { cancel: vi.fn() };
    document.dispatchEvent(new CustomEvent('turbo:visit', { detail: { url: 'http://example.com/home', action: 'advance' } }));
  };

  const stopVisit = () => {
    delete (navigator as TurboNavigator).currentVisit;
  };

  const endSubmission = (
    action:string,
    detail:{ success:boolean; fetchResponse?:{ redirected:boolean } },
  ) => {
    const form = document.createElement('form');
    form.action = action;
    document.body.append(form);
    form.dispatchEvent(new CustomEvent('turbo:submit-end', { bubbles: true, detail }));
    form.remove();
  };

  const restoreTo = (restorationIndex:number) => {
    history.replaceState({ ...(originalHistoryState as object), turbo: { restorationIndex } }, '');
    document.dispatchEvent(new CustomEvent('turbo:visit', { detail: { url: 'http://example.com/list', action: 'restore' } }));
  };

  beforeEach(() => {
    originalOpenProject = window.OpenProject;
    window.OpenProject = new OpenProject();
    unsent = true;
    confirm = vi.fn().mockReturnValue(false);
    vi.stubGlobal('confirm', confirm);
    originalHistoryState = history.state;
    history.replaceState({ ...(originalHistoryState as object), turbo: { restorationIndex: 3 } }, '');
    guard = new UnsentChangesGuard(() => unsent, () => MESSAGE);
  });

  afterEach(() => {
    guard.destroy();
    stopVisit();
    history.replaceState(originalHistoryState, '');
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

    it('asks even while a form submission is pending', () => {
      window.OpenProject.pageState = 'submitted';

      expect(unload().defaultPrevented).toBe(true);
    });

    it('does not ask again after the user confirmed leaving through the application', () => {
      confirm.mockReturnValue(true);
      visit();
      startVisit();

      expect(unload().defaultPrevented).toBe(false);
    });

    it('asks again when the confirmed visit never started', () => {
      confirm.mockReturnValue(true);
      visit();

      expect(unload().defaultPrevented).toBe(true);
    });

    it('asks again when the confirmed navigation stayed on the page', () => {
      confirm.mockReturnValue(true);
      visit();
      startVisit();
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

  describe('when a form was submitted', () => {
    it('does not ask for the redirect after a form for this page, nor when it loads a new page', () => {
      endSubmission(window.location.href, { success: true, fetchResponse: { redirected: true } });

      expect(visit().defaultPrevented).toBe(false);
      expect(confirm).not.toHaveBeenCalled();

      startVisit();

      expect(unload().defaultPrevented).toBe(false);
    });

    it('asks for later navigation when the response stayed on the page', () => {
      endSubmission(window.location.href, { success: true, fetchResponse: { redirected: false } });

      expect(visit().defaultPrevented).toBe(true);
    });

    it('asks for the redirect after a form for another page', () => {
      endSubmission('/meetings', { success: true, fetchResponse: { redirected: true } });

      expect(visit().defaultPrevented).toBe(true);
    });

    it('asks for later navigation when the submission failed', () => {
      endSubmission(window.location.href, { success: false });

      expect(visit().defaultPrevented).toBe(true);
    });
  });

  describe('when the navigation stays on this page', () => {
    it('does not ask for a link to an anchor on it', () => {
      expect(visit(`${window.location.href.split('#')[0]}#content`).defaultPrevented).toBe(false);
      expect(confirm).not.toHaveBeenCalled();
    });

    it('does not ask when the page is refreshed', () => {
      expect(visit(window.location.href).defaultPrevented).toBe(false);
      expect(confirm).not.toHaveBeenCalled();
    });
  });

  describe('when Turbo stops the confirmed visit, as for a stream link that keeps the document open', () => {
    it('asks again on unload and for the next navigation', () => {
      confirm.mockReturnValueOnce(true);
      visit();
      startVisit();
      stopVisit();

      expect(unload().defaultPrevented).toBe(true);
      expect(visit().defaultPrevented).toBe(true);
      expect(confirm).toHaveBeenCalledTimes(2);
    });
  });

  describe('when another link is followed while the confirmed visit is loading', () => {
    it('does not ask again', () => {
      confirm.mockReturnValueOnce(true);
      visit();
      startVisit();

      expect(visit().defaultPrevented).toBe(false);

      startVisit();

      expect(unload().defaultPrevented).toBe(false);
      expect(confirm).toHaveBeenCalledOnce();
    });
  });

  describe('when another guard already stopped the navigation', () => {
    it('does not ask a second time', () => {
      const cancel = (event:Event) => event.preventDefault();
      document.addEventListener('turbo:before-visit', cancel, { capture: true });

      try {
        expect(visit().defaultPrevented).toBe(true);
        expect(confirm).not.toHaveBeenCalled();
      } finally {
        document.removeEventListener('turbo:before-visit', cancel, { capture: true });
      }
    });
  });

  describe('when going back or forward in the history', () => {
    let cancel:ReturnType<typeof vi.fn<() => void>>;
    let go:ReturnType<typeof vi.spyOn>;

    beforeEach(() => {
      cancel = vi.fn<() => void>();
      (navigator as TurboNavigator).currentVisit = { cancel };
      go = vi.spyOn(history, 'go').mockImplementation(() => undefined);
    });

    afterEach(() => {
      go.mockRestore();
      document.documentElement.removeAttribute('aria-busy');
    });

    it('keeps the document and moves the history back to it when the user cancels', () => {
      document.documentElement.setAttribute('aria-busy', 'true');
      restoreTo(2);

      expect(confirm).toHaveBeenCalledWith(MESSAGE);
      expect(cancel).toHaveBeenCalledOnce();
      expect(go).toHaveBeenCalledWith(1);
      expect(document.documentElement.hasAttribute('aria-busy')).toBe(false);
    });

    it('cancels the visit back to the document without asking again', () => {
      restoreTo(2);
      restoreTo(3);

      expect(cancel).toHaveBeenCalledTimes(2);
      expect(confirm).toHaveBeenCalledOnce();
    });

    it('moves forward to the document when the user cancels going forward', () => {
      restoreTo(5);

      expect(go).toHaveBeenCalledWith(-2);
    });

    it('asks again on the next move after staying', () => {
      restoreTo(2);
      restoreTo(3);
      restoreTo(2);

      expect(confirm).toHaveBeenCalledTimes(2);
    });

    it('does not ask when the history only moves within the document', () => {
      restoreTo(3);

      expect(confirm).not.toHaveBeenCalled();
      expect(cancel).not.toHaveBeenCalled();
      expect(go).not.toHaveBeenCalled();
    });

    it('asks again when the move back to the document did not happen', () => {
      restoreTo(2);
      restoreTo(0);

      expect(confirm).toHaveBeenCalledTimes(2);
      expect(go).toHaveBeenLastCalledWith(3);
    });

    it('asks for an entry without a history index and restores the document when the user cancels', () => {
      const documentUrl = window.location.href;
      const documentState = history.state as unknown;
      const pushState = vi.spyOn(history, 'pushState').mockImplementation(() => undefined);
      history.replaceState({ ...(originalHistoryState as object), turbo: { restorationIdentifier: 'calendar' } }, '');
      document.dispatchEvent(new CustomEvent('turbo:visit', { detail: { url: '/calendar', action: 'restore' } }));

      try {
        expect(confirm).toHaveBeenCalledWith(MESSAGE);
        expect(cancel).toHaveBeenCalledOnce();
        expect(go).not.toHaveBeenCalled();
        expect(pushState).toHaveBeenCalledWith(documentState, '', documentUrl);
      } finally {
        pushState.mockRestore();
      }
    });

    it('lets the visit go on when the user confirms', () => {
      confirm.mockReturnValue(true);
      restoreTo(2);

      expect(cancel).not.toHaveBeenCalled();
      expect(go).not.toHaveBeenCalled();
      expect(unload().defaultPrevented).toBe(false);
    });

    it('does not ask once every change is sent', () => {
      unsent = false;
      restoreTo(2);

      expect(confirm).not.toHaveBeenCalled();
      expect(cancel).not.toHaveBeenCalled();
    });

    it('ignores visits that are not restorations', () => {
      document.dispatchEvent(new CustomEvent('turbo:visit', { detail: { url: '/home', action: 'advance' } }));

      expect(confirm).not.toHaveBeenCalled();
      expect(cancel).not.toHaveBeenCalled();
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
