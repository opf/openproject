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

import { HocuspocusProvider } from '@hocuspocus/provider';
import { act, renderHook } from '@testing-library/react';
import {
  PROVIDER_AUTH_ERROR_EVENT,
  ProviderAuthErrorKind,
} from 'core-stimulus/services/documents/token-refresh.service';
import * as Y from 'yjs';
import { useCollaboration } from './useCollaboration';

type Listener = () => void;

class FakeProvider {
  synced = false;
  document = new Y.Doc();
  private listeners = new Map<string, Set<Listener>>();

  on(event:string, listener:Listener) {
    const registered = this.listeners.get(event) ?? new Set<Listener>();
    registered.add(listener);
    this.listeners.set(event, registered);
  }

  off(event:string, listener:Listener) {
    this.listeners.get(event)?.delete(listener);
  }

  emit(event:string) {
    if (event === 'synced') {
      if (this.synced) {
        return;
      }

      this.synced = true;
    }

    if (event === 'disconnect') {
      this.synced = false;
    }

    this.listeners.get(event)?.forEach((listener) => listener());
  }
}

function dispatchAuthError(kind:ProviderAuthErrorKind) {
  document.dispatchEvent(new CustomEvent(PROVIDER_AUTH_ERROR_EVENT, { detail: { kind, message: 'test' } }));
}

describe('useCollaboration', () => {
  let provider:FakeProvider;

  const render = () => renderHook(() => useCollaboration(provider as unknown as HocuspocusProvider));

  beforeEach(() => {
    vi.useFakeTimers({ toFake: ['setTimeout', 'clearTimeout'] });
    provider = new FakeProvider();
  });

  afterEach(() => {
    vi.useRealTimers();
  });

  describe('when the provider disconnects', () => {
    describe('after the provider synced', () => {
      it('keeps an empty document editable (soft offline)', () => {
        const { result } = render();

        act(() => provider.emit('synced'));
        act(() => provider.emit('disconnect'));

        expect(result.current.isLoading).toBe(false);
        expect(result.current.offlineMode).toBe(false);

        act(() => { vi.advanceTimersByTime(4_999); });

        expect(result.current.offlineMode).toBe(false);

        act(() => { vi.advanceTimersByTime(1); });

        expect(result.current.offlineMode).toBe(true);
        expect(result.current.blockingOffline).toBe(false);
        expect(result.current.isLoading).toBe(false);
      });
    });

    describe('before the provider synced', () => {
      it('keeps loading, then blocks at the initial timeout', () => {
        const { result } = render();

        act(() => { vi.advanceTimersByTime(2_000); });
        act(() => provider.emit('disconnect'));

        expect(result.current.isLoading).toBe(true);

        act(() => { vi.advanceTimersByTime(2_999); });

        expect(result.current.isLoading).toBe(true);
        expect(result.current.offlineMode).toBe(false);

        act(() => { vi.advanceTimersByTime(1); });

        expect(result.current.isLoading).toBe(false);
        expect(result.current.offlineMode).toBe(true);
        expect(result.current.blockingOffline).toBe(true);
      });
    });

    describe('with a document loaded from the cache', () => {
      it('is soft offline after the initial timeout', () => {
        provider.document.getText('cached').insert(0, 'cached content');

        const { result } = render();

        expect(result.current.isLoading).toBe(true);

        act(() => { vi.advanceTimersByTime(5_000); });

        expect(result.current.isLoading).toBe(false);
        expect(result.current.offlineMode).toBe(true);
        expect(result.current.blockingOffline).toBe(false);
      });
    });
  });

  describe('when the web server refuses the token', () => {
    describe('with access denied', () => {
      it('blocks permanently, even after a later sync', () => {
        const { result } = render();

        act(() => provider.emit('synced'));
        act(() => dispatchAuthError('access_denied'));

        expect(result.current.blockingOffline).toBe(true);

        act(() => provider.emit('disconnect'));
        act(() => provider.emit('synced'));

        expect(result.current.blockingOffline).toBe(true);
        expect(result.current.offlineMode).toBe(true);
      });

      it('does not report an ended session', () => {
        const { result } = render();

        act(() => provider.emit('synced'));
        act(() => dispatchAuthError('access_denied'));

        expect(result.current.blockingOffline).toBe(true);
        expect(result.current.sessionEnded).toBe(false);
      });
    });

    describe('with an ended session', () => {
      it('blocks permanently, even after a later sync', () => {
        const { result } = render();

        act(() => provider.emit('synced'));
        act(() => dispatchAuthError('session_ended'));

        expect(result.current.blockingOffline).toBe(true);
        expect(result.current.sessionEnded).toBe(true);

        act(() => provider.emit('disconnect'));
        act(() => provider.emit('synced'));
        act(() => { vi.advanceTimersByTime(5_000); });

        expect(result.current.blockingOffline).toBe(true);
        expect(result.current.sessionEnded).toBe(true);
        expect(result.current.offlineMode).toBe(true);
      });

      describe('and access denied afterwards', () => {
        it('keeps reporting an ended session', () => {
          const { result } = render();

          act(() => provider.emit('synced'));
          act(() => dispatchAuthError('session_ended'));
          act(() => dispatchAuthError('access_denied'));

          expect(result.current.sessionEnded).toBe(true);
        });
      });
    });
  });

  describe('when the page is restored from the back/forward cache', () => {
    it('reports loading from then on, also when the provider syncs again', () => {
      const { result } = render();

      act(() => provider.emit('synced'));

      expect(result.current.isLoading).toBe(false);

      act(() => { window.dispatchEvent(new PageTransitionEvent('pageshow', { persisted: true })); });

      expect(result.current.isLoading).toBe(true);

      act(() => provider.emit('disconnect'));
      act(() => provider.emit('synced'));

      expect(result.current.isLoading).toBe(true);
    });
  });

  describe('on any other auth error', () => {
    it('goes soft offline at once and recovers on sync', () => {
      const { result } = render();

      act(() => provider.emit('synced'));
      act(() => dispatchAuthError('token_refresh'));

      expect(result.current.offlineMode).toBe(true);
      expect(result.current.blockingOffline).toBe(false);

      act(() => provider.emit('disconnect'));
      act(() => provider.emit('synced'));

      expect(result.current.offlineMode).toBe(false);
      expect(result.current.blockingOffline).toBe(false);
    });
  });
});
