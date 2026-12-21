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

import type { HocuspocusProvider } from '@hocuspocus/provider';
import * as Y from 'yjs';

type Listener = (payload:{ number:number }) => void;

export const documentStore = (doc:Y.Doc) => doc.getXmlFragment('document-store');

export const firstParagraph = (doc:Y.Doc) => documentStore(doc).get(0) as Y.XmlElement;

export const textOfFirstParagraph = (doc:Y.Doc) => firstParagraph(doc).get(0) as Y.XmlText;

export function writeParagraph(doc:Y.Doc, content:string) {
  const paragraph = new Y.XmlElement('paragraph');
  paragraph.insert(0, [new Y.XmlText(content)]);
  documentStore(doc).push([paragraph]);
}

/** A provider whose server is played by the test: edits count as unsynced until acknowledged. */
export class FakeHocuspocusProvider {
  synced = false;
  unsyncedChanges = 0;
  document = new Y.Doc();
  private listeners = new Set<Listener>();

  get hasUnsyncedChanges() {
    return this.unsyncedChanges > 0;
  }

  get listenerCount() {
    return this.listeners.size;
  }

  get asProvider() {
    return this as unknown as HocuspocusProvider;
  }

  on(_event:'unsyncedChanges', listener:Listener) {
    this.listeners.add(listener);
  }

  off(_event:'unsyncedChanges', listener:Listener) {
    this.listeners.delete(listener);
  }

  edit(change:() => void) {
    this.document.transact(change);
    this.unsyncedChanges += 1;
  }

  typeText(content = ' text') {
    this.edit(() => {
      const text = textOfFirstParagraph(this.document);
      text.insert(text.length, content);
    });
  }

  receiveFromServer(change:(serverDoc:Y.Doc) => void) {
    const server = new Y.Doc();
    Y.applyUpdate(server, Y.encodeStateAsUpdate(this.document));
    change(server);
    Y.applyUpdate(this.document, Y.encodeStateAsUpdate(server, Y.encodeStateVector(this.document)), this);
    server.destroy();
  }

  acknowledge() {
    this.synced = true;
    this.unsyncedChanges = 0;
    this.listeners.forEach((listener) => listener({ number: 0 }));
  }
}
