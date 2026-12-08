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
  let cache:{ evict:ReturnType<typeof vi.fn>; evictNow:ReturnType<typeof vi.fn>; close:ReturnType<typeof vi.fn> };
  let provider:HocuspocusProvider;
  let authErrors:CustomEvent<{ kind:string }>[];

  const recordAuthError = (event:Event) => authErrors.push(event as CustomEvent<{ kind:string }>);

  beforeEach(async () => {
    authErrors = [];
    cache = { evict: vi.fn().mockResolvedValue(undefined), evictNow: vi.fn(), close: vi.fn() };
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
           data-init-yjs-provider-refresh-url-value="/documents/1/refresh_token"></div>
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
      it('keeps the offline copy, stops the refresh and the socket, and announces the ended session once', async () => {
        const fetchToken = vi.spyOn(TokenRefreshService, 'fetchToken').mockRejectedValue(new RefreshError('session_ended', 'HTTP 401', 401));
        const disconnectSocket = vi.spyOn(HocuspocusProviderWebsocket.prototype, 'disconnect');

        await vi.advanceTimersByTimeAsync(8000);

        expect(authErrors.map((event) => event.detail.kind)).toEqual(['session_ended']);
        expect(cache.evict).not.toHaveBeenCalled();
        expect(cache.close).not.toHaveBeenCalled();
        expect(disconnectSocket).toHaveBeenCalledOnce();

        await vi.advanceTimersByTimeAsync(60_000);

        expect(fetchToken).toHaveBeenCalledOnce();
      });
    });

    describe('with an ended session on reconnect', () => {
      it('rejects the token request, keeps the offline copy and makes no further request', async () => {
        const fetchToken = vi.spyOn(TokenRefreshService, 'fetchToken').mockRejectedValue(new RefreshError('session_ended', 'HTTP 401', 401));
        const disconnectSocket = vi.spyOn(HocuspocusProviderWebsocket.prototype, 'disconnect');
        const requestToken = provider.configuration.token as () => Promise<string>;

        await expect(requestToken()).resolves.toBe('initial-token');
        await expect(requestToken()).rejects.toMatchObject({ kind: 'session_ended' });

        expect(authErrors.map((event) => event.detail.kind)).toEqual(['session_ended']);
        expect(cache.evict).not.toHaveBeenCalled();
        expect(disconnectSocket).toHaveBeenCalledOnce();

        await expect(requestToken()).rejects.toMatchObject({ kind: 'session_ended' });
        await vi.advanceTimersByTimeAsync(60_000);

        expect(fetchToken).toHaveBeenCalledOnce();
        expect(authErrors).toHaveLength(1);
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
    const markSynced = (target:HocuspocusProvider = provider) => {
      target.synced = true;
      target.unsyncedChanges = 0;
    };

    const loseConnection = () => provider.onClose();

    const hidePage = (persisted = false) => window.dispatchEvent(new PageTransitionEvent('pagehide', { persisted }));

    const leave = async () => {
      ctx.container.querySelector('[data-controller="init-yjs-provider"]')!.remove();
      await ctx.nextFrame();
    };

    describe('by navigating within the application', () => {
      describe('with every edit sent', () => {
        beforeEach(() => markSynced());

        it('deletes the offline copy', async () => {
          await leave();

          expect(cache.evictNow).toHaveBeenCalledOnce();
          expect(cache.close).not.toHaveBeenCalled();
        });
      });

      describe('with unsent edits', () => {
        beforeEach(() => {
          markSynced();
          provider.incrementUnsyncedChanges();
        });

        it('keeps the offline copy', async () => {
          await leave();

          expect(cache.close).toHaveBeenCalledOnce();
          expect(cache.evictNow).not.toHaveBeenCalled();
        });
      });

      describe('before the provider has synced', () => {

        it('keeps the offline copy', async () => {
          await leave();

          expect(cache.close).toHaveBeenCalledOnce();
          expect(cache.evictNow).not.toHaveBeenCalled();
        });
      });

      describe('with every edit sent and the connection lost afterwards', () => {
        beforeEach(() => {
          markSynced();
          loseConnection();
        });

        it('deletes the offline copy', async () => {
          await leave();

          expect(cache.evictNow).toHaveBeenCalledOnce();
          expect(cache.close).not.toHaveBeenCalled();
        });
      });

      describe('with an edit made after the connection was lost', () => {
        beforeEach(() => {
          markSynced();
          loseConnection();
          provider.incrementUnsyncedChanges();
        });

        it('keeps the offline copy', async () => {
          await leave();

          expect(cache.close).toHaveBeenCalledOnce();
          expect(cache.evictNow).not.toHaveBeenCalled();
        });
      });

      describe('after the session ended', () => {
        beforeEach(async () => {
          vi.spyOn(TokenRefreshService, 'fetchToken').mockRejectedValue(new RefreshError('session_ended', 'HTTP 401', 401));
          const requestToken = provider.configuration.token as () => Promise<string>;
          await requestToken();
          await requestToken().catch(() => undefined);
          markSynced();
        });

        it('keeps the offline copy', async () => {
          await leave();

          expect(cache.close).toHaveBeenCalledOnce();
          expect(cache.evictNow).not.toHaveBeenCalled();
        });
      });
    });

    describe('by closing, reloading or leaving the page', () => {
      describe('with every edit sent', () => {
        beforeEach(() => markSynced());

        it('deletes the offline copy when the page enters the back/forward cache', () => {
          hidePage(true);

          expect(cache.evictNow).toHaveBeenCalledOnce();
        });

        it('deletes the offline copy when the browser closed the connection before hiding the page', () => {
          loseConnection();
          hidePage();

          expect(cache.evictNow).toHaveBeenCalledOnce();
        });

        it('deletes the offline copy once when the controller disconnects afterwards', async () => {
          hidePage();
          await leave();

          expect(cache.evictNow).toHaveBeenCalledOnce();
          expect(cache.close).not.toHaveBeenCalled();
        });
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
});
