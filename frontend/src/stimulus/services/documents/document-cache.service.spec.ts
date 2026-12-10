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

import * as Y from 'yjs';
import { afterAll, afterEach, beforeAll, beforeEach, describe, expect, it, vi } from 'vitest';
import { DocumentCache } from './document-cache.service';

const documentName = 'http://localhost/api/v3/documents/1';
const dbPrefix = 'op-document:';

function setCurrentUser(id:string|null, loggedIn = true) {
  document.head.querySelector('meta[name="current_user"]')?.remove();
  if (id === null) return;

  const meta = document.createElement('meta');
  meta.name = 'current_user';
  meta.dataset.id = id;
  meta.dataset.loggedIn = String(loggedIn);
  document.head.appendChild(meta);
}

function textOf(doc:Y.Doc):string {
  return doc.getText('t').toJSON();
}

async function cachedDatabaseNames() {
  const databases = await indexedDB.databases();
  return databases.map((db) => db.name!).filter((name) => name.startsWith(dbPrefix));
}

async function storedUpdateCount(name:string) {
  const db = await new Promise<IDBDatabase>((resolve, reject) => {
    const request = indexedDB.open(name);
    request.onsuccess = () => resolve(request.result);
    request.onerror = () => reject(new Error('open failed'));
  });
  const count = await new Promise<number>((resolve) => {
    const request = db.transaction('updates').objectStore('updates').count();
    request.onsuccess = () => resolve(request.result);
  });
  db.close();
  return count;
}

describe('document cache', () => {
  const caches:DocumentCache[] = [];

  // The library leaves its own open chain unhandled when the open fails, and some browsers report
  // that rejection after the test that provoked it has finished.
  const ignoreOpenFailure = (event:PromiseRejectionEvent) => {
    if ((event.reason as Error|undefined)?.message === 'blocked') event.preventDefault();
  };

  beforeAll(() => window.addEventListener('unhandledrejection', ignoreOpenFailure));
  afterAll(() => window.removeEventListener('unhandledrejection', ignoreOpenFailure));

  beforeEach(() => setCurrentUser('7'));

  afterEach(async () => {
    vi.restoreAllMocks();
    caches.splice(0).forEach((cache) => cache.close());
    await Promise.all(['7', '8'].map((id) => {
      setCurrentUser(id);
      return DocumentCache.evict(documentName);
    }));
    setCurrentUser(null);
  });

  async function track(doc:Y.Doc) {
    const cache = await DocumentCache.open(documentName, doc);
    expect(cache).not.toBeNull();
    caches.push(cache!);
    return cache!;
  }

  it('restores content for the same user and document, but not for another user', async () => {
    const first = new Y.Doc();
    const cache = await track(first);
    first.getText('t').insert(0, 'offline edit');
    cache.close();

    const restored = new Y.Doc();
    await track(restored);
    expect(textOf(restored)).toBe('offline edit');

    setCurrentUser('8');
    const other = new Y.Doc();
    await track(other);
    expect(textOf(other)).toBe('');
  });

  it('evicts through a handle and by document name', async () => {
    const doc = new Y.Doc();
    const cache = await track(doc);
    doc.getText('t').insert(0, 'to be evicted');

    await cache.evict();
    expect(await cachedDatabaseNames()).toHaveLength(0);

    const fresh = new Y.Doc();
    const reopened = await track(fresh);
    expect(textOf(fresh)).toBe('');
    reopened.close();
    expect(await cachedDatabaseNames()).toHaveLength(1);

    await DocumentCache.evict(documentName);
    expect(await cachedDatabaseNames()).toHaveLength(0);
  });

  describe('when a document is opened right after a synchronous eviction', () => {
    it('saves its edits, without the evicted content', async () => {
      const doc = new Y.Doc();
      const cache = await track(doc);
      doc.getText('t').insert(0, 'before eviction');

      cache.evictNow();
      const reopenedDoc = new Y.Doc();
      const reopened = await track(reopenedDoc);
      expect(textOf(reopenedDoc)).toBe('');

      reopenedDoc.getText('t').insert(0, 'after eviction');
      reopened.close();

      const restored = new Y.Doc();
      await track(restored);
      expect(textOf(restored)).toBe('after eviction');
    });
  });

  describe('for a logged-out user', () => {
    it('does not cache', async () => {
      setCurrentUser('2', false);
      expect(await DocumentCache.open(documentName, new Y.Doc())).toBeNull();
      expect(await cachedDatabaseNames()).toHaveLength(0);
    });
  });

  describe('when the database stops being usable', () => {
    describe('when another handle evicts the database', () => {
      it('keeps other update listeners running', async () => {
        const evictingCache = await track(new Y.Doc());
        const second = new Y.Doc();
        const secondCache = await track(second);
        const listener = vi.fn();
        second.on('update', listener);
        expect(secondCache.isSaving).toBe(true);

        await evictingCache.evict();

        expect(() => second.getText('t').insert(0, 'after eviction')).not.toThrow();
        expect(listener).toHaveBeenCalledTimes(1);
        expect(secondCache.isSaving).toBe(false);
      });
    });

    describe('when the browser closes the connection', () => {
      it('keeps other update listeners running', async () => {
        const doc = new Y.Doc();
        const cache = await track(doc);
        const listener = vi.fn();
        doc.on('update', listener);

        (cache as unknown as { persistence:{ db:IDBDatabase } }).persistence.db.close();

        expect(() => doc.getText('t').insert(0, 'first')).not.toThrow();
        expect(() => doc.getText('t').insert(0, 'second')).not.toThrow();
        expect(listener).toHaveBeenCalledTimes(2);
        expect(cache.isSaving).toBe(false);
      });
    });

    describe('once a write to the database fails', () => {
      it('stops saving, but keeps the doc updating', async () => {
        const doc = new Y.Doc();
        const cache = await track(doc);
        const { db } = (cache as unknown as { persistence:{ db:IDBDatabase } }).persistence;
        const listener = vi.fn();
        doc.on('update', listener);
        doc.getText('t').insert(0, 'saved');

        const aborted = new Promise((resolve) => db.addEventListener('abort', resolve, { once: true }));
        db.transaction('updates', 'readwrite').abort();
        await aborted;
        const storedBefore = await storedUpdateCount(`${dbPrefix}7:${documentName}`);

        expect(() => doc.getText('t').insert(0, 'not saved')).not.toThrow();

        expect(listener).toHaveBeenCalledTimes(2);
        expect(await storedUpdateCount(`${dbPrefix}7:${documentName}`)).toBe(storedBefore);
        expect(cache.isSaving).toBe(false);
      });
    });
  });

  describe('when the database cannot be opened', () => {
    describe('when the open times out', () => {
      it('leaves nothing attached to the doc', async () => {
        const realOpen = indexedDB.open.bind(indexedDB);
        const hung = {} as IDBOpenDBRequest;
        vi.spyOn(indexedDB, 'open').mockImplementation(() => hung);
        const doc = new Y.Doc();

        const cache = await DocumentCache.open(documentName, doc, { timeoutMs: 20 });
        expect(cache).toBeNull();

        const lateOpen = realOpen(`${dbPrefix}7:${documentName}`);
        lateOpen.onupgradeneeded = (event) => hung.onupgradeneeded?.call(lateOpen, event);
        await new Promise<void>((resolve) => {
          lateOpen.onsuccess = (event) => {
            hung.onsuccess?.call(lateOpen, event);
            resolve();
          };
        });

        doc.getText('t').insert(0, 'still usable');
        expect(textOf(doc)).toBe('still usable');
        vi.restoreAllMocks();
        expect(await storedUpdateCount(`${dbPrefix}7:${documentName}`)).toBe(0);
      });
    });

    describe('when the open fails', () => {
      it('resolves to no cache promptly', async () => {
        vi.spyOn(indexedDB, 'open').mockImplementation(() => {
          const request = {} as IDBOpenDBRequest;
          setTimeout(() => request.onerror?.call(request, { target: { error: new Error('blocked') } } as unknown as Event));
          return request;
        });
        const doc = new Y.Doc();
        const startedAt = performance.now();

        const cache = await DocumentCache.open(documentName, doc, { timeoutMs: 5000 });

        expect(cache).toBeNull();
        expect(performance.now() - startedAt).toBeLessThan(1000);
        expect(() => doc.getText('t').insert(0, 'still usable')).not.toThrow();
      });
    });
  });

  describe('when the previous connection is still committing', () => {
    async function reopenAfterClosing(closes:number) {
      const cache = await track(new Y.Doc());
      const { db } = (cache as unknown as { persistence:{ db:IDBDatabase } }).persistence;
      const flush = {} as IDBTransaction;
      vi.spyOn(db, 'transaction').mockReturnValueOnce(flush);
      const order:string[] = [];
      const realOpen = indexedDB.open.bind(indexedDB);
      vi.spyOn(indexedDB, 'open').mockImplementation((...args) => {
        order.push('open');
        return realOpen(...args);
      });

      Array.from({ length: closes }).forEach(() => cache.close());
      const reopening = DocumentCache.open(documentName, new Y.Doc());
      await indexedDB.databases();
      expect(flush.oncomplete).toBeTypeOf('function');
      order.push('flushed');
      flush.oncomplete?.(new Event('complete'));

      expect(await reopening).not.toBeNull();
      return order;
    }

    describe('after one close', () => {
      it('opens the next connection only after the commit finished', async () => {
        expect(await reopenAfterClosing(1)).toEqual(['flushed', 'open']);
      });
    });

    describe('after two closes', () => {
      it('opens the next connection only after the first close finished committing', async () => {
        expect(await reopenAfterClosing(2)).toEqual(['flushed', 'open']);
      });
    });
  });

  describe('when a stale copy meets a document that changed on the server', () => {
    function syncBothWays(a:Y.Doc, b:Y.Doc) {
      Y.applyUpdate(a, Y.encodeStateAsUpdate(b, Y.encodeStateVector(a)));
      Y.applyUpdate(b, Y.encodeStateAsUpdate(a, Y.encodeStateVector(b)));
    }

    function editElsewhere(server:Y.Doc) {
      const otherClient = new Y.Doc();
      Y.applyUpdate(otherClient, Y.encodeStateAsUpdate(server));
      const text = otherClient.getText('t');
      text.delete(6, 5);
      text.insert(6, 'everyone');
      Y.applyUpdate(server, Y.encodeStateAsUpdate(otherClient));
    }

    async function saveCopyThenCloseTab(extraOfflineEdit?:(doc:Y.Doc) => void) {
      const original = new Y.Doc();
      const cache = await track(original);
      original.getText('t').insert(0, 'Hello world');

      const server = new Y.Doc();
      Y.applyUpdate(server, Y.encodeStateAsUpdate(original));

      extraOfflineEdit?.(original);
      cache.close();

      return server;
    }

    it('does not undo edits other users made after this copy was saved', async () => {
      const server = await saveCopyThenCloseTab();
      editElsewhere(server);

      const reopened = new Y.Doc();
      await track(reopened);
      expect(textOf(reopened)).toBe('Hello world');
      syncBothWays(reopened, server);

      expect(textOf(server)).toBe('Hello everyone');
      expect(textOf(reopened)).toBe('Hello everyone');
    });

    it('keeps edits that were never sent, next to the changes made on the server', async () => {
      const server = await saveCopyThenCloseTab((doc) => doc.getText('t').insert(11, '!'));
      editElsewhere(server);

      const reopened = new Y.Doc();
      await track(reopened);
      expect(textOf(reopened)).toBe('Hello world!');
      syncBothWays(reopened, server);

      expect(textOf(reopened)).toBe(textOf(server));
      expect(textOf(server)).toMatch(/^Hello (everyone!|!everyone)$/);
    });
  });
});
