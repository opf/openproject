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

import { HocuspocusProvider, HocuspocusProviderWebsocket } from '@hocuspocus/provider';
import { vi } from 'vitest';
import * as Y from 'yjs';
import { LiveCollaborationManager } from 'core-stimulus/helpers/live-collaboration-helpers';
import { DocumentCache } from 'core-stimulus/services/documents/document-cache.service';
import {
  PROVIDER_AUTH_ERROR_EVENT,
  RefreshError,
  TokenRefreshService,
} from 'core-stimulus/services/documents/token-refresh.service';
import {
  setupStimulusTest,
  stubPendingPluginContext,
  stubPluginContext,
  type StimulusTestContext,
} from 'core-stimulus/test-helpers';
import InitYjsProviderController from './init-yjs-provider.controller';

describe('InitYjsProviderController', () => {
  let ctx:StimulusTestContext;
  let cache:{
    evict:ReturnType<typeof vi.fn>;
    evictNow:ReturnType<typeof vi.fn>;
    close:ReturnType<typeof vi.fn>;
    isSaving:boolean;
  };
  let provider:HocuspocusProvider;
  let authErrors:CustomEvent<{ kind:string }>[];

  const recordAuthError = (event:Event) => authErrors.push(event as CustomEvent<{ kind:string }>);

  const markSynced = (target:HocuspocusProvider = provider) => {
    target.synced = true;
    target.unsyncedChanges = 0;
  };

  const loseConnection = () => provider.onClose();

  const endSessionOnReconnect = async () => {
    vi.spyOn(TokenRefreshService, 'fetchToken').mockRejectedValue(new RefreshError('session_ended', 'HTTP 401', 401));
    const requestToken = provider.configuration.token as () => Promise<string>;
    await requestToken();
    await requestToken().catch(() => undefined);
  };

  // The server has acknowledged every edit, so the offline copy holds nothing it lacks.
  const noPendingChanges = [
    { state: 'with every edit sent', arrange: () => markSynced() },
    {
      state: 'with every edit sent and the connection lost afterwards',
      arrange: () => {
        markSynced();
        loseConnection();
      },
    },
  ];

  // The offline copy may hold edits the server lacks.
  const pendingChanges = [
    {
      state: 'with unsent edits',
      arrange: () => {
        markSynced();
        provider.incrementUnsyncedChanges();
      },
    },
    { state: 'before the provider has synced', arrange: () => undefined },
    {
      state: 'with an edit made after the connection was lost',
      arrange: () => {
        markSynced();
        loseConnection();
        provider.incrementUnsyncedChanges();
      },
    },
  ];

  beforeEach(async () => {
    authErrors = [];
    cache = { evict: vi.fn().mockResolvedValue(undefined), evictNow: vi.fn(), close: vi.fn(), isSaving: true };
    document.addEventListener(PROVIDER_AUTH_ERROR_EVENT, recordAuthError);

    stubPluginContext({ services: { pathHelperService: { loginPath: () => '/op/login' } } });

    vi.spyOn(DocumentCache, 'open').mockResolvedValue(cache as unknown as DocumentCache);
    vi.spyOn(HocuspocusProviderWebsocket.prototype, 'connect').mockResolvedValue(undefined);
    const initialize = vi.spyOn(LiveCollaborationManager, 'initializeYjsProvider');

    vi.useFakeTimers({ toFake: ['setTimeout', 'clearTimeout'] });
    ctx = await setupStimulusTest({ controllers: { 'init-yjs-provider': InitYjsProviderController } });
    await ctx.mount(`
      <div data-controller="init-yjs-provider"
           data-init-yjs-provider-hocuspocus-url-value="ws://collab.test"
           data-init-yjs-provider-token-payload-value="initial-token"
           data-init-yjs-provider-document-name-value="document-1"
           data-init-yjs-provider-token-expires-in-seconds-value="10"
           data-init-yjs-provider-refresh-url-value="/documents/1/refresh_token"
           data-init-yjs-provider-unsent-changes-kept-message-value="Unsent changes are kept"
           data-init-yjs-provider-unsent-changes-lost-message-value="Unsent changes are lost"></div>
    `);
    await ctx.nextFrame();

    provider = initialize.mock.calls[0][0];
  });

  afterEach(() => {
    try {
      ctx.dispose();
    } finally {
      document.removeEventListener(PROVIDER_AUTH_ERROR_EVENT, recordAuthError);
      vi.useRealTimers();
      vi.restoreAllMocks();
    }
  });

  describe('when the web server refuses the token', () => {
    describe('with access denied', () => {
      it('evicts the offline copy and announces the denial once, and refuses later token requests', async () => {
        const fetchToken = vi.spyOn(TokenRefreshService, 'fetchToken').mockRejectedValue(new RefreshError('access_denied', 'HTTP 403', 403));

        await vi.advanceTimersByTimeAsync(8000);

        expect(fetchToken).toHaveBeenCalledWith('/documents/1/refresh_token', '/op/login');
        expect(cache.evict).toHaveBeenCalledOnce();
        expect(authErrors.map((event) => event.detail.kind)).toEqual(['access_denied']);

        const requestToken = provider.configuration.token as () => Promise<string>;
        await expect(requestToken()).rejects.toMatchObject({ kind: 'access_denied' });

        expect(cache.evict).toHaveBeenCalledOnce();
        expect(authErrors).toHaveLength(1);
      });
    });

    describe('with an ended session on the periodic refresh', () => {
      let fetchToken:ReturnType<typeof vi.spyOn>;
      let disconnectSocket:ReturnType<typeof vi.spyOn>;

      const endSession = () => vi.advanceTimersByTimeAsync(8000);

      beforeEach(() => {
        fetchToken = vi.spyOn(TokenRefreshService, 'fetchToken').mockRejectedValue(new RefreshError('session_ended', 'HTTP 401', 401));
        disconnectSocket = vi.spyOn(HocuspocusProviderWebsocket.prototype, 'disconnect');
      });

      it('stops the refresh and the socket, and announces the ended session once', async () => {
        await endSession();

        expect(authErrors.map((event) => event.detail.kind)).toEqual(['session_ended']);
        expect(disconnectSocket).toHaveBeenCalledOnce();

        await vi.advanceTimersByTimeAsync(60_000);

        expect(fetchToken).toHaveBeenCalledOnce();
      });

      describe.each(noPendingChanges)('$state', ({ arrange }) => {
        beforeEach(() => arrange());

        it('deletes the offline copy', async () => {
          await endSession();

          expect(cache.evict).toHaveBeenCalledOnce();
        });
      });

      describe.each(pendingChanges)('$state', ({ arrange }) => {
        beforeEach(() => arrange());

        it('keeps the offline copy', async () => {
          await endSession();

          expect(cache.evict).not.toHaveBeenCalled();
          expect(cache.close).not.toHaveBeenCalled();
        });
      });
    });

    describe('with an ended session on reconnect', () => {
      it('rejects the token request and makes no further request', async () => {
        const fetchToken = vi.spyOn(TokenRefreshService, 'fetchToken').mockRejectedValue(new RefreshError('session_ended', 'HTTP 401', 401));
        const disconnectSocket = vi.spyOn(HocuspocusProviderWebsocket.prototype, 'disconnect');
        const requestToken = provider.configuration.token as () => Promise<string>;

        await expect(requestToken()).resolves.toBe('initial-token');
        await expect(requestToken()).rejects.toMatchObject({ kind: 'session_ended' });

        expect(authErrors.map((event) => event.detail.kind)).toEqual(['session_ended']);
        expect(disconnectSocket).toHaveBeenCalledOnce();

        await expect(requestToken()).rejects.toMatchObject({ kind: 'session_ended' });
        await vi.advanceTimersByTimeAsync(60_000);

        expect(fetchToken).toHaveBeenCalledOnce();
        expect(authErrors).toHaveLength(1);
      });

      describe.each(noPendingChanges)('$state', ({ arrange }) => {
        beforeEach(() => arrange());

        it('deletes the offline copy', async () => {
          await endSessionOnReconnect();

          expect(cache.evict).toHaveBeenCalledOnce();
        });
      });

      describe.each(pendingChanges)('$state', ({ arrange }) => {
        beforeEach(() => arrange());

        it('keeps the offline copy', async () => {
          await endSessionOnReconnect();

          expect(cache.evict).not.toHaveBeenCalled();
          expect(cache.close).not.toHaveBeenCalled();
        });
      });
    });
  });

  describe('when a session is set up', () => {
    describe('with a disconnect while waiting for the app services', () => {
      it('opens nothing, so the offline copy cannot be left open', async () => {
        const resolveContext = stubPendingPluginContext();
        const open = vi.spyOn(DocumentCache, 'open').mockClear();
        const initialize = vi.spyOn(LiveCollaborationManager, 'initializeYjsProvider').mockClear();

        await ctx.mount(`
          <div id="pending-editor"
               data-controller="init-yjs-provider"
               data-init-yjs-provider-hocuspocus-url-value="ws://collab.test"
               data-init-yjs-provider-token-payload-value="initial-token"
               data-init-yjs-provider-document-name-value="document-2"
               data-init-yjs-provider-token-expires-in-seconds-value="10"
               data-init-yjs-provider-refresh-url-value="/documents/2/refresh_token"></div>
        `);

        ctx.container.querySelector('#pending-editor')!.remove();
        await ctx.nextFrame();

        resolveContext({ services: { pathHelperService: { loginPath: () => '/op/login' } } });
        await ctx.nextFrame();

        expect(open).not.toHaveBeenCalled();
        expect(initialize).not.toHaveBeenCalled();
      });
    });

    describe('with a second session starting without a disconnect', () => {
      it('releases the first offline copy and refresh timer', async () => {
        const fetchToken = vi.spyOn(TokenRefreshService, 'fetchToken')
          .mockResolvedValue({ encrypted_token: 'refreshed-token', expires_in_seconds: 1000 });
        const secondCache = { evict: vi.fn().mockResolvedValue(undefined), close: vi.fn() };
        vi.spyOn(DocumentCache, 'open').mockResolvedValue(secondCache as unknown as DocumentCache);

        LiveCollaborationManager.destroyIfOwner(provider);
        ctx.getController<InitYjsProviderController>('init-yjs-provider').connect();
        await ctx.nextFrame();

        expect(cache.close).toHaveBeenCalledOnce();
        expect(cache.evict).not.toHaveBeenCalled();
        expect(secondCache.close).not.toHaveBeenCalled();

        await vi.advanceTimersByTimeAsync(8000);

        expect(fetchToken).toHaveBeenCalledOnce();
      });
    });
  });

  describe('when the user leaves the document', () => {
    const hidePage = (persisted = false) => {
      window.dispatchEvent(new PageTransitionEvent('pagehide', { persisted }));
    };

    const leave = async () => {
      ctx.container.querySelector('[data-controller="init-yjs-provider"]')!.remove();
      await ctx.nextFrame();
    };

    describe('by navigating within the application', () => {
      describe.each(noPendingChanges)('$state', ({ arrange }) => {
        beforeEach(() => arrange());

        it('deletes the offline copy', async () => {
          await leave();

          expect(cache.evictNow).toHaveBeenCalledOnce();
          expect(cache.close).not.toHaveBeenCalled();
        });
      });

      describe.each(pendingChanges)('$state', ({ arrange }) => {
        beforeEach(() => arrange());

        it('keeps the offline copy and closes it', async () => {
          await leave();

          expect(cache.evictNow).not.toHaveBeenCalled();
          expect(cache.close).toHaveBeenCalledOnce();
        });
      });

      describe('with an edit made while the connection was lost', () => {
        beforeEach(() => {
          markSynced();
          loseConnection();
          provider.document.getMap('content').set('key', 'offline edit');
        });

        it('keeps the offline copy and closes it', async () => {
          await leave();

          expect(cache.evictNow).not.toHaveBeenCalled();
          expect(cache.close).toHaveBeenCalledOnce();
        });

        describe('and acknowledged after the reconnect', () => {
          beforeEach(() => {
            provider.startSync();
            provider.decrementUnsyncedChanges();
          });

          it('deletes the offline copy', async () => {
            await leave();

            expect(cache.evictNow).toHaveBeenCalledOnce();
            expect(cache.close).not.toHaveBeenCalled();
          });
        });
      });

      describe('after the session ended with every edit sent', () => {
        beforeEach(async () => {
          markSynced();
          await endSessionOnReconnect();
        });

        it('does not delete the offline copy again', async () => {
          await leave();

          expect(cache.evict).toHaveBeenCalledOnce();
          expect(cache.evictNow).not.toHaveBeenCalled();
          expect(cache.close).not.toHaveBeenCalled();
        });
      });

      describe('after the session ended with unsent edits', () => {
        beforeEach(async () => {
          markSynced();
          provider.incrementUnsyncedChanges();
          await endSessionOnReconnect();
        });

        it('keeps the offline copy', async () => {
          await leave();

          expect(cache.evict).not.toHaveBeenCalled();
          expect(cache.evictNow).not.toHaveBeenCalled();
          expect(cache.close).toHaveBeenCalledOnce();
        });
      });
    });

    // Only a controller that disconnects closes the copy it keeps. After `pagehide` the page is
    // gone or frozen, so the copy stays open.
    describe.each([
      { way: 'by closing the tab, reloading or loading another page', persisted: false },
      { way: 'by going back or forward into the back/forward cache', persisted: true },
    ])('$way', ({ persisted }) => {
      describe('with every edit sent', () => {
        beforeEach(() => markSynced());

        it('deletes the offline copy', () => {
          hidePage(persisted);

          expect(cache.evictNow).toHaveBeenCalledOnce();
          expect(cache.close).not.toHaveBeenCalled();
        });
      });

      // Needed for Firefox: it closes the WebSocket before it fires `pagehide`, so the provider is
      // already disconnected when the page is left. A check of the connection state here once kept
      // the offline copy on every page load in Firefox.
      describe('with every edit sent and the connection closed by Firefox before `pagehide`', () => {
        beforeEach(() => {
          markSynced();
          loseConnection();
        });

        it('deletes the offline copy', () => {
          hidePage(persisted);

          expect(cache.evictNow).toHaveBeenCalledOnce();
          expect(cache.close).not.toHaveBeenCalled();
        });
      });

      describe('with unsent edits', () => {
        beforeEach(() => {
          markSynced();
          provider.incrementUnsyncedChanges();
        });

        it('keeps the offline copy open', () => {
          hidePage(persisted);

          expect(cache.evictNow).not.toHaveBeenCalled();
          expect(cache.close).not.toHaveBeenCalled();
        });
      });
    });

    describe('by hiding the page and then disconnecting the controller', () => {
      beforeEach(() => markSynced());

      it('deletes the offline copy once', async () => {
        hidePage();
        await leave();

        expect(cache.evictNow).toHaveBeenCalledOnce();
        expect(cache.close).not.toHaveBeenCalled();
      });
    });

    describe('with a session adopted from another controller', () => {
      beforeEach(() => {
        const adopted = new HocuspocusProvider({
          url: 'ws://collab.test', name: 'document-1', document: new Y.Doc(), token: 'other-token',
        });
        LiveCollaborationManager.initializeYjsProvider(adopted, adopted.document, 'document-1');
        ctx.getController<InitYjsProviderController>('init-yjs-provider').connect();
        markSynced(adopted);
      });

      it('deletes nothing', async () => {
        hidePage();
        await leave();

        expect(cache.evictNow).not.toHaveBeenCalled();
        expect(cache.close).toHaveBeenCalledOnce();
      });
    });
  });

  describe('when the user tries to leave', () => {
    let confirm:ReturnType<typeof vi.fn>;

    const unload = () => {
      const event = new Event('beforeunload', { cancelable: true });
      window.dispatchEvent(event);
      return event.defaultPrevented;
    };

    const navigate = () => {
      const event = new CustomEvent('turbo:before-visit', { detail: { url: '/home' }, cancelable: true });
      document.dispatchEvent(event);
      return event.defaultPrevented;
    };

    const edit = () => provider.document.getText('content').insert(0, 'x');

    const withUnsentEdit = () => {
      markSynced();
      edit();
    };

    beforeEach(() => {
      confirm = vi.fn().mockReturnValue(false);
      vi.stubGlobal('confirm', confirm);
    });

    afterEach(() => vi.unstubAllGlobals());

    describe.each([
      { state: 'with unsent edits', arrange: withUnsentEdit },
      {
        state: 'with an edit made after the connection was lost',
        arrange: () => {
          markSynced();
          loseConnection();
          edit();
        },
      },
      { state: 'with an edit made before the provider has synced', arrange: edit },
    ])('$state', ({ arrange }) => {
      beforeEach(() => arrange());

      it('asks before the page is unloaded', () => {
        expect(unload()).toBe(true);
      });

      it('asks before navigating, saying the edits are kept', () => {
        expect(navigate()).toBe(true);
        expect(confirm).toHaveBeenCalledWith('Unsent changes are kept');
      });
    });

    describe.each([
      ...noPendingChanges,
      { state: 'before the provider has synced without edits', arrange: () => undefined },
      { state: 'with only the sync handshake unanswered', arrange: () => provider.forceSync() },
      {
        state: 'with an edit that the server acknowledged after a reconnect',
        arrange: () => {
          markSynced();
          loseConnection();
          edit();
          provider.forceSync();
          provider.decrementUnsyncedChanges();
        },
      },
    ])('$state', ({ arrange }) => {
      beforeEach(() => arrange());

      it('lets the user leave without asking', () => {
        expect(unload()).toBe(false);
        expect(navigate()).toBe(false);
        expect(confirm).not.toHaveBeenCalled();
      });
    });

    describe('without an offline copy', () => {
      beforeEach(async () => {
        vi.spyOn(DocumentCache, 'open').mockResolvedValue(null);
        const initialize = vi.spyOn(LiveCollaborationManager, 'initializeYjsProvider').mockClear();
        LiveCollaborationManager.destroyIfOwner(provider);
        ctx.getController<InitYjsProviderController>('init-yjs-provider').connect();
        await ctx.nextFrame();
        provider = initialize.mock.calls[0][0];
        withUnsentEdit();
      });

      it('says that the edits are lost', () => {
        expect(navigate()).toBe(true);
        expect(confirm).toHaveBeenCalledWith('Unsent changes are lost');
      });
    });

    describe('with edits restored from the offline copy', () => {
      beforeEach(async () => {
        vi.spyOn(DocumentCache, 'open').mockImplementation((_name, doc) => {
          doc.getText('content').insert(0, 'kept offline');
          return Promise.resolve(cache as unknown as DocumentCache);
        });
        const initialize = vi.spyOn(LiveCollaborationManager, 'initializeYjsProvider').mockClear();
        LiveCollaborationManager.destroyIfOwner(provider);
        ctx.getController<InitYjsProviderController>('init-yjs-provider').connect();
        await ctx.nextFrame();
        provider = initialize.mock.calls[0][0];
      });

      it('asks before the server has them', () => {
        expect(unload()).toBe(true);
      });

      it('lets the user leave once the server acknowledged them', () => {
        provider.forceSync();
        provider.decrementUnsyncedChanges();

        expect(unload()).toBe(false);
      });
    });

    describe('when the offline copy stopped saving', () => {
      beforeEach(() => {
        cache.isSaving = false;
        withUnsentEdit();
      });

      it('says that the edits are lost', () => {
        expect(navigate()).toBe(true);
        expect(confirm).toHaveBeenCalledWith('Unsent changes are lost');
      });
    });

    describe('after the page came back from the back/forward cache with every edit sent', () => {
      beforeEach(() => {
        markSynced();
        window.dispatchEvent(new PageTransitionEvent('pagehide', { persisted: true }));
        edit();
      });

      it('still asks, saying that the edits are lost', () => {
        expect(unload()).toBe(true);
        expect(navigate()).toBe(true);
        expect(confirm).toHaveBeenCalledWith('Unsent changes are lost');
      });
    });

    describe.each([
      { refusal: 'access_denied', status: 403 },
      { refusal: 'session_ended', status: 401 },
    ] as const)('after the server refused the session with $refusal', ({ refusal, status }) => {
      beforeEach(async () => {
        withUnsentEdit();
        vi.spyOn(TokenRefreshService, 'fetchToken').mockRejectedValue(new RefreshError(refusal, `HTTP ${status}`, status));
        await vi.advanceTimersByTimeAsync(8000);
      });

      it('lets the user leave without asking, since staying cannot send the edits', () => {
        expect(unload()).toBe(false);
        expect(navigate()).toBe(false);
      });
    });

    describe('after the document was left', () => {
      beforeEach(async () => {
        withUnsentEdit();
        ctx.container.querySelector('[data-controller="init-yjs-provider"]')!.remove();
        await ctx.nextFrame();
      });

      it('no longer asks', () => {
        expect(unload()).toBe(false);
        expect(navigate()).toBe(false);
      });
    });

    describe('with read-only access', () => {
      beforeEach(async () => {
        ctx.container.querySelector('[data-controller="init-yjs-provider"]')!.remove();
        const initialize = vi.spyOn(LiveCollaborationManager, 'initializeYjsProvider').mockClear();
        await ctx.mount(`
          <div data-controller="init-yjs-provider"
               data-init-yjs-provider-hocuspocus-url-value="ws://collab.test"
               data-init-yjs-provider-token-payload-value="initial-token"
               data-init-yjs-provider-document-name-value="document-3"
               data-init-yjs-provider-token-expires-in-seconds-value="10"
               data-init-yjs-provider-refresh-url-value="/documents/3/refresh_token"
               data-init-yjs-provider-readonly-value="true"
               data-init-yjs-provider-unsent-changes-kept-message-value="Unsent changes are kept"
               data-init-yjs-provider-unsent-changes-lost-message-value="Unsent changes are lost"></div>
        `);
        await ctx.nextFrame();
        provider = initialize.mock.calls[0][0];
        withUnsentEdit();
      });

      it('never asks', () => {
        expect(unload()).toBe(false);
        expect(navigate()).toBe(false);
      });
    });
  });
});
