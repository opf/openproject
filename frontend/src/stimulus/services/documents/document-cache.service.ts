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

import type * as Y from 'yjs';
import { IndexeddbPersistence } from 'y-indexeddb';
import { getMetaValue } from 'core-app/core/setup/globals/global-helpers';

const DB_PREFIX = 'op-document:';
const DEFAULT_TIMEOUT_MS = 3000;
const BLOCKED_GRACE_MS = 1000;

interface OpenOptions {
  timeoutMs?:number;
}

export class DocumentCache {
  private static previousClose:Promise<void> = Promise.resolve();

  static async open(
    documentName:string,
    doc:Y.Doc,
    { timeoutMs = DEFAULT_TIMEOUT_MS }:OpenOptions = {},
  ):Promise<DocumentCache|null> {
    const name = DocumentCache.databaseName(documentName);
    if (!name) return null;

    await DocumentCache.previousClose;

    let persistence:IndexeddbPersistence;
    try {
      persistence = new IndexeddbPersistence(name, doc);
    } catch {
      return null;
    }

    DocumentCache.detachOnFailedWrite(persistence, doc);

    const opening = DocumentCache.connection(persistence);
    opening
      .then((db) => {
        DocumentCache.detachOnVersionChange(persistence, db);
        DocumentCache.detachOnAbortedTransaction(persistence, db);
      })
      .catch(() => {
        // A failed open is reported through the readiness race below.
      });

    const cachedContentApplied = persistence.whenSynced.then(() => true);

    const openFailed = new Promise<boolean>((resolve) => {
      opening.catch(() => resolve(false));
    });

    let timeout:ReturnType<typeof setTimeout>|undefined;
    const timedOut = new Promise<boolean>((resolve) => {
      timeout = setTimeout(() => resolve(false), timeoutMs);
    });

    const ready = await Promise.race([cachedContentApplied, openFailed, timedOut]);
    clearTimeout(timeout);

    if (!ready) {
      void DocumentCache.detach(persistence);
      return null;
    }

    return new DocumentCache(name, persistence);
  }

  static async evict(documentName:string):Promise<void> {
    const name = DocumentCache.databaseName(documentName);
    if (!name) return;

    await DocumentCache.deleteDatabase(name);
  }

  private constructor(
    private readonly name:string,
    private readonly persistence:IndexeddbPersistence,
  ) {}

  // Firefox rejects a write on a connection opened while the previous connection to the same
  // database is still committing, so the next open waits for those commits.
  close():void {
    const { persistence } = this;
    const flushed = DocumentCache.bounded((finish) => {
      DocumentCache.connection(persistence)
        .then((db) => {
          const transaction = db.transaction(Array.from(db.objectStoreNames), 'readwrite');
          transaction.oncomplete = finish;
          transaction.onabort = finish;
          transaction.onerror = finish;
        })
        .catch(finish);
    });
    void DocumentCache.detach(persistence);
    DocumentCache.previousClose = DocumentCache.previousClose.then(() => flushed);
  }

  /** Starts the deletion synchronously, for a page that is being left. */
  evictNow():void {
    void DocumentCache.detach(this.persistence);
    this.persistence.db?.close();
    void DocumentCache.deleteDatabase(this.name);
  }

  async evict():Promise<void> {
    const { db } = this.persistence;
    // Listeners are removed synchronously by destroy, and the clear transaction is created in the
    // same tick, so no update can be written in between and the queued close waits for the clear.
    const detached = DocumentCache.detach(this.persistence);

    if (db) {
      await DocumentCache.clearStores(db);
    }

    await detached;
    await DocumentCache.deleteDatabase(this.name);
  }

  /**
   * Name of the cache database: one per user and document. Scoping by user keeps one person's
   * unsynced edits from loading under another account on a shared browser. Null when nobody is
   * logged in, which means: do not cache.
   *
   * @example
   * "op-document:42:https://example.org/api/v3/documents/7"
   */
  private static databaseName(documentName:string):string|null {
    if (getMetaValue('current_user', 'loggedIn') !== 'true') return null;

    const userId = getMetaValue('current_user', 'id');
    if (!userId) return null;

    return `${DB_PREFIX}${userId}:${documentName}`;
  }

  /**
   * The library's internal open promise, which it does not expose. Its public ready signal never
   * settles when IndexedDB is unavailable (private browsing, blocked site data), while this
   * promise rejects, so opening can give up at once instead of waiting out the timeout. It also
   * hands over the connection as soon as it opens, before cached content has been applied.
   */
  private static connection(persistence:IndexeddbPersistence):Promise<IDBDatabase> {
    // eslint-disable-next-line no-underscore-dangle
    return persistence._db;
  }

  /**
   * A deleted database leaves the library's connection closed but still attached to the doc,
   * and its next write would throw inside the doc's update emit.
   */
  private static detachOnVersionChange(persistence:IndexeddbPersistence, db:IDBDatabase):void {
    const closeConnection = db.onversionchange;
    db.onversionchange = (event) => {
      void DocumentCache.detach(persistence);
      closeConnection?.call(db, event);
    };
  }

  /**
   * The offline copy is saved in the same step that hands each edit to the collaboration server.
   * If the save throws there, which it does once the browser has closed the database, the
   * document stops handing over edits altogether and nothing typed afterwards is synced.
   * A failed save therefore only stops offline saving for this page; editing and sync continue.
   *
   * @see https://github.com/yjs/y-indexeddb/issues/48
   */
  private static detachOnFailedWrite(persistence:IndexeddbPersistence, doc:Y.Doc):void {
    // eslint-disable-next-line no-underscore-dangle
    const storeUpdate = persistence._storeUpdate;

    const guarded = (update:Uint8Array, origin:unknown) => {
      try {
        storeUpdate(update, origin);
      } catch {
        void DocumentCache.detach(persistence);
      }
    };

    doc.off('update', storeUpdate);
    // eslint-disable-next-line no-underscore-dangle
    persistence._storeUpdate = guarded;
    doc.on('update', guarded);
  }

  /**
   * Saves run in the background, so a failed one (quota exceeded, aborted transaction) cannot be
   * caught where it is started. After any aborted transaction the stored copy may be missing an
   * edit, so saving stops for this page. The stored copy is kept, not deleted.
   */
  private static detachOnAbortedTransaction(persistence:IndexeddbPersistence, db:IDBDatabase):void {
    db.addEventListener('abort', () => {
      void DocumentCache.detach(persistence);
    });
  }

  private static async detach(persistence:IndexeddbPersistence):Promise<void> {
    try {
      await persistence.destroy();
    } catch {
      // The database never opened, so there is nothing to close.
    }
  }

  private static clearStores(db:IDBDatabase):Promise<void> {
    return DocumentCache.bounded((finish) => {
      const stores = Array.from(db.objectStoreNames);
      const transaction = db.transaction(stores, 'readwrite');
      stores.forEach((store) => transaction.objectStore(store).clear());
      transaction.oncomplete = finish;
      transaction.onerror = finish;
      transaction.onabort = finish;
    });
  }

  private static deleteDatabase(name:string):Promise<void> {
    return DocumentCache.bounded((finish) => {
      const request = indexedDB.deleteDatabase(name);
      // TODO(COMMS-649 debug): remove temporary logging
      console.log('[evict] deleteDatabase', name);
      request.onsuccess = () => {
        console.log('[evict] deleteDatabase success', name);
        finish();
      };
      request.onerror = () => {
        console.log('[evict] deleteDatabase error', name, request.error);
        finish();
      };
      request.onblocked = () => console.log('[evict] deleteDatabase blocked', name);
    });
  }

  /**
   * Resolves when the operation finishes, or after a grace period so a blocked one never hangs
   * the caller.
   */
  private static bounded(start:(finish:() => void) => void):Promise<void> {
    return new Promise((resolve) => {
      const grace = setTimeout(resolve, BLOCKED_GRACE_MS);
      const finish = () => {
        clearTimeout(grace);
        resolve();
      };

      try {
        start(finish);
      } catch {
        finish();
      }
    });
  }
}
