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
import { Controller } from '@hotwired/stimulus';
import { LiveCollaborationManager } from 'core-stimulus/helpers/live-collaboration-helpers';
import { useAngularServices, type PickedServices, type ServiceKey } from 'core-stimulus/mixins/use-angular-services';
import { DocumentCache } from 'core-stimulus/services/documents/document-cache.service';
import {
  PROVIDER_AUTH_ERROR_EVENT,
  ProviderAuthErrorKind,
  RefreshError,
  TokenRefreshService,
} from 'core-stimulus/services/documents/token-refresh.service';
import { UnsentChangesGuard } from 'core-stimulus/services/documents/unsent-changes-guard.service';
import * as Y from 'yjs';

type RefusalKind = Extract<ProviderAuthErrorKind, 'access_denied' | 'session_ended'>;

const REFUSAL_MESSAGES:Record<RefusalKind, string> = {
  access_denied: 'Access to the document was revoked',
  session_ended: 'The session has ended',
};

export default class extends Controller {
  static services:ServiceKey[] = ['pathHelperService'];

  static values = {
    hocuspocusUrl: String,
    tokenPayload: String,
    documentName: String,
    tokenExpiresInSeconds: Number,
    refreshUrl: String,
    readonly: Boolean,
    unsentChangesKeptMessage: String,
    unsentChangesLostMessage: String,
  };

  declare readonly hocuspocusUrlValue:string;
  declare readonly tokenPayloadValue:string;
  declare readonly documentNameValue:string;
  declare readonly tokenExpiresInSecondsValue:number;
  declare readonly refreshUrlValue:string;
  declare readonly readonlyValue:boolean;
  declare readonly unsentChangesKeptMessageValue:string;
  declare readonly unsentChangesLostMessageValue:string;

  declare services:Promise<PickedServices<'pathHelperService'>>;

  private tokenRefreshService:TokenRefreshService | null = null;
  private unsentChangesGuard:UnsentChangesGuard | null = null;
  private ownedProvider:HocuspocusProvider | null = null;
  private cache:DocumentCache | null = null;
  private cacheProvider:HocuspocusProvider | null = null;
  private readonly syncedProviders = new WeakSet<HocuspocusProvider>();
  private readonly providersWithUnsentEdits = new WeakSet<HocuspocusProvider>();
  private currentToken = '';
  private canUseCachedToken = true;
  private refusal:RefusalKind | null = null;
  private run:AbortController | null = null;

  initialize():void {
    useAngularServices(this);
  }

  connect():void {
    window.addEventListener('pagehide', this.onPageHide);
    this.guardUnsentChanges();

    if (this.hasLiveSession()) {
      this.adoptLiveSession();
      return;
    }

    this.run?.abort();
    this.run = new AbortController();
    void this.setUp(this.run.signal);
  }

  disconnect():void {
    window.removeEventListener('pagehide', this.onPageHide);
    this.unsentChangesGuard?.destroy();
    this.unsentChangesGuard = null;
    this.run?.abort();
    this.run = null;

    this.deleteCacheWhenFullySynced();
    this.releaseSessionResources();

    // Only destroy if we still own the active provider. During Turbo navigation,
    // a new controller may have already replaced it — see destroyIfOwner().
    if (this.ownedProvider) {
      LiveCollaborationManager.destroyIfOwner(this.ownedProvider);
      this.ownedProvider = null;
    }
  }

  private readonly onPageHide = ():void => {
    this.deleteCacheWhenFullySynced();
  };

  private deleteCacheWhenFullySynced():void {
    if (!this.cache || !this.everyEditSent()) return;

    this.cache.evictNow();
    this.cache = null;
    this.cacheProvider = null;
  }

  /**
   * The connection state cannot be used here: Firefox closes the WebSocket before `pagehide`, and
   * an ended session stops it. The provider's unsynced-changes count survives the close. It counts
   * every local edit, also offline ones, and is reset at each sync handshake, so zero after a sync
   * means that the server has acknowledged every edit.
   */
  private everyEditSent():boolean {
    const provider = this.cacheProvider;
    if (!provider || provider !== this.ownedProvider) return false;

    return this.syncedProviders.has(provider) && !provider.hasUnsyncedChanges;
  }

  private guardUnsentChanges():void {
    if (this.readonlyValue || this.unsentChangesGuard) return;

    this.unsentChangesGuard = new UnsentChangesGuard(
      () => this.hasUnsentEdits(),
      () => (this.cache?.isSaving ? this.unsentChangesKeptMessageValue : this.unsentChangesLostMessageValue),
    );
  }

  private hasUnsentEdits():boolean {
    const provider = this.ownedProvider;
    if (this.refusal || !provider) return false;

    return this.providersWithUnsentEdits.has(provider)
      && (provider.hasUnsyncedChanges || !this.syncedProviders.has(provider));
  }

  /**
   * The provider sets its unsynced count to 1 at every sync handshake, also when nothing was
   * edited, so the count alone does not tell whether the user has unsent edits.
   */
  private trackUnsentEdits(provider:HocuspocusProvider, doc:Y.Doc):void {
    doc.on('update', (_update:Uint8Array, origin:unknown) => {
      if (origin !== provider) this.providersWithUnsentEdits.add(provider);
    });
    provider.on('unsyncedChanges', ({ number }:{ number:number }) => {
      if (number === 0) this.providersWithUnsentEdits.delete(provider);
    });
  }

  private releaseSessionResources():void {
    this.tokenRefreshService?.destroy();
    this.tokenRefreshService = null;

    this.cache?.close();
    this.cache = null;
    this.cacheProvider = null;
  }

  private hasLiveSession():boolean {
    return LiveCollaborationManager.getCurrentSessionFor(this.documentNameValue) !== null;
  }

  /**
   * If a provider for this document is already live, don't build a duplicate - adopt it.
   * Stimulus can fire connect() a second time (HMR replay, Turbo morph, parent re-attach)
   * without firing disconnect(); building a fresh Y.Doc + provider in that case would destroy
   * the live one and wipe the editor's Y.UndoManager mid-session.
   */
  private adoptLiveSession():void {
    const existing = LiveCollaborationManager.getCurrentSessionFor(this.documentNameValue);
    this.ownedProvider = existing?.provider ?? null;
  }

  /**
   * The cache is opened before the provider exists so that cached content is already in the
   * document when the editor first renders.
   */
  private async setUp(signal:AbortSignal):Promise<void> {
    const { pathHelperService } = await this.services;
    const signInPath = pathHelperService.loginPath();

    const doc = new Y.Doc();
    let cache:DocumentCache | null = null;

    try {
      cache = await DocumentCache.open(this.documentNameValue, doc);

      if (signal.aborted) {
        this.release(doc, cache);
        return;
      }

      if (this.hasLiveSession()) {
        this.adoptLiveSession();
        this.release(doc, cache);
        return;
      }

      this.startSession(doc, cache, signInPath, signal);
    } catch (error) {
      this.releaseUnlessHandedOver(doc, cache);
      this.reportSetUpFailure(error);
    }
  }

  private startSession(doc:Y.Doc, cache:DocumentCache | null, signInPath:string, signal:AbortSignal):void {
    this.releaseSessionResources();

    const provider = this.createProvider(doc, signal);
    provider.on('synced', () => this.syncedProviders.add(provider));
    this.trackUnsentEdits(provider, doc);
    if (doc.store.clients.size > 0) this.providersWithUnsentEdits.add(provider);
    const refreshService = this.createTokenRefreshService(provider, signInPath);

    this.cache = cache;
    this.cacheProvider = provider;
    this.refusal = null;
    this.currentToken = this.tokenPayloadValue;
    this.canUseCachedToken = true;
    this.tokenRefreshService = refreshService;
    this.ownedProvider = provider;

    LiveCollaborationManager.initializeYjsProvider(provider, doc, this.documentNameValue);

    if (this.tokenExpiresInSecondsValue) {
      refreshService.scheduleRefresh(this.tokenExpiresInSecondsValue);
    }
  }

  private createProvider(doc:Y.Doc, signal:AbortSignal):HocuspocusProvider {
    return new HocuspocusProvider({
      url: this.hocuspocusUrlValue,
      name: this.documentNameValue,
      token: () => this.getToken(signal),
      document: doc,
      onAuthenticationFailed: ({ reason }) => {
        if (this.refusal || signal.aborted) return;

        this.dispatchAuthError('authentication', reason);
      },
    });
  }

  /**
   * On initial load, the DOM token is fresh. On reconnection (e.g., after server restart),
   * we must fetch a fresh token since the cached one may be expired.
   */
  private async getToken(signal:AbortSignal):Promise<string> {
    const refreshService = this.tokenRefreshService;
    if (signal.aborted || !refreshService) {
      throw new RefreshError('unavailable', 'Collaboration session ended');
    }

    if (this.refusal) {
      throw new RefreshError(this.refusal, REFUSAL_MESSAGES[this.refusal]);
    }

    if (this.canUseCachedToken) {
      this.canUseCachedToken = false;
      return this.currentToken;
    }

    try {
      const data = await refreshService.acquireToken();
      this.currentToken = data.encrypted_token;
      return this.currentToken;
    } catch (error) {
      if (error instanceof RefreshError && !signal.aborted) {
        this.handleRefusal(error);
      }
      throw error;
    }
  }

  private createTokenRefreshService(provider:HocuspocusProvider, signInPath:string):TokenRefreshService {
    return new TokenRefreshService(
      provider,
      this.refreshUrlValue,
      signInPath,
      (newToken) => {
        this.currentToken = newToken;
        this.canUseCachedToken = true;
      },
      (error) => this.handleRefreshFailure(error),
    );
  }

  private handleRefreshFailure(error:RefreshError):void {
    if (this.handleRefusal(error)) return;

    this.dispatchAuthError('token_refresh', error.message);
  }

  /**
   * The web server refused the token. Access loss deletes the offline copy and keeps unsynced
   * edits from being pushed later. An ended session keeps the copy only while it holds unsent
   * edits, so the same user can sign in again and sync them. The provider and document stay alive
   * because the editor still references them.
   *
   * Returns whether the error was a refusal.
   */
  private handleRefusal(error:RefreshError):boolean {
    if (!error.isAccessDenied && !error.isSessionEnded) return false;
    if (this.refusal) return true;

    const kind:RefusalKind = error.isAccessDenied ? 'access_denied' : 'session_ended';
    this.refusal = kind;

    this.tokenRefreshService?.destroy();
    this.stopSocket();
    if (kind === 'access_denied' || this.everyEditSent()) void this.evictCache();

    this.dispatchAuthError(kind, REFUSAL_MESSAGES[kind]);
    return true;
  }

  private stopSocket():void {
    this.ownedProvider?.configuration.websocketProvider.disconnect();
  }

  private evictCache():Promise<void> {
    const { cache } = this;
    this.cache = null;
    this.cacheProvider = null;

    if (cache) {
      return cache.evict();
    }

    return DocumentCache.evict(this.documentNameValue);
  }

  private dispatchAuthError(kind:ProviderAuthErrorKind, message:string):void {
    document.dispatchEvent(new CustomEvent(PROVIDER_AUTH_ERROR_EVENT, { detail: { kind, message } }));
  }

  private releaseUnlessHandedOver(doc:Y.Doc, cache:DocumentCache | null):void {
    const handedOver = LiveCollaborationManager.getCurrentSessionFor(this.documentNameValue)?.doc === doc;
    if (handedOver) return;

    this.release(doc, cache);
  }

  private release(doc:Y.Doc, cache:DocumentCache | null):void {
    cache?.close();
    doc.destroy();
  }

  private reportSetUpFailure(error:unknown):void {
    const cause = error instanceof Error ? error : new Error(String(error));
    this.application.handleError(cause, 'Error setting up the collaboration session', { identifier: this.identifier });
  }
}
