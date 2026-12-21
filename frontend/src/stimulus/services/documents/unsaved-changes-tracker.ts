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
import { isEqual } from 'lodash-es';
import * as Y from 'yjs';

type RootTypeConstructor = new () => Y.AbstractType<unknown>;

/** `toString` of XML types drops attribute values that are not strings. */
function contentOfType(type:Y.AbstractType<unknown>):unknown {
  if (type instanceof Y.XmlText) return type.toDelta();
  if (type instanceof Y.XmlElement) {
    return { name: type.nodeName, attributes: type.getAttributes(), children: type.toArray().map(contentOfType) };
  }
  if (type instanceof Y.XmlFragment) return type.toArray().map(contentOfType);

  return type.toJSON();
}

/**
 * Keeps a copy of the content the server has acknowledged, to tell whether the document holds
 * unsaved changes. The provider's unsynced-changes count cannot tell: an undo is one more change
 * to send, and content restored from the local cache was never counted.
 */
export class UnsavedChangesTracker {
  private readonly confirmed = new Y.Doc();

  constructor(private readonly provider:HocuspocusProvider) {
    provider.on('unsyncedChanges', this.onUnsyncedChanges);
    provider.document.on('update', this.onUpdate);

    if (provider.synced && !provider.hasUnsyncedChanges) this.confirmAll();
  }

  hasUnsavedChanges():boolean {
    return !isEqual(this.contentOf(this.provider.document), this.contentOf(this.confirmed));
  }

  destroy():void {
    this.provider.off('unsyncedChanges', this.onUnsyncedChanges);
    this.provider.document.off('update', this.onUpdate);
    this.confirmed.destroy();
  }

  private readonly onUnsyncedChanges = ({ number }:{ number:number }):void => {
    if (number === 0) this.confirmAll();
  };

  private readonly onUpdate = (update:Uint8Array, origin:unknown):void => {
    if (origin === this.provider) Y.applyUpdate(this.confirmed, update);
  };

  private confirmAll():void {
    Y.applyUpdate(this.confirmed, Y.encodeStateAsUpdate(this.provider.document, Y.encodeStateVector(this.confirmed)));
  }

  /** Updates alone leave the copy's root types untyped, so both documents are read with the editor document's types. */
  private contentOf(doc:Y.Doc):Record<string, unknown> {
    const content:Record<string, unknown> = {};
    this.provider.document.share.forEach((type, name) => {
      content[name] = contentOfType(doc.get(name, type.constructor as RootTypeConstructor));
    });
    return content;
  }
}
