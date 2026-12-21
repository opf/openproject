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
import {
  documentStore,
  FakeHocuspocusProvider,
  firstParagraph,
  textOfFirstParagraph,
  writeParagraph,
} from './testing/fake-hocuspocus-provider';
import { UnsavedChangesTracker } from './unsaved-changes-tracker';

describe('UnsavedChangesTracker', () => {
  let provider:FakeHocuspocusProvider;
  let tracker:UnsavedChangesTracker;

  const fragment = () => documentStore(provider.document);
  const text = () => textOfFirstParagraph(provider.document);
  const edit = (change:() => void) => provider.edit(change);
  const setLevel = (level:number) => edit(() => firstParagraph(provider.document).setAttribute('props', { level } as unknown as string));

  const track = () => {
    tracker = new UnsavedChangesTracker(provider.asProvider);
  };

  const startWithNewProvider = () => {
    tracker.destroy();
    provider = new FakeHocuspocusProvider();
  };

  beforeEach(() => {
    provider = new FakeHocuspocusProvider();
    track();
    provider.receiveFromServer((doc) => writeParagraph(doc, 'Saved'));
    provider.acknowledge();
  });

  afterEach(() => {
    tracker.destroy();
  });

  it('reports no unsaved changes for content from the server', () => {
    expect(tracker.hasUnsavedChanges()).toBe(false);
  });

  it('reports an edit the server has not acknowledged', () => {
    provider.typeText();

    expect(tracker.hasUnsavedChanges()).toBe(true);
  });

  it('reports no unsaved changes once the server acknowledges the edit', () => {
    provider.typeText();
    provider.acknowledge();

    expect(tracker.hasUnsavedChanges()).toBe(false);
  });

  it('reports no unsaved changes once every unacknowledged edit is undone', () => {
    const undoManager = new Y.UndoManager(fragment(), { captureTimeout: 0 });
    provider.typeText();
    edit(() => fragment().push([new Y.XmlElement('paragraph')]));

    undoManager.undo();
    expect(tracker.hasUnsavedChanges()).toBe(true);

    undoManager.undo();
    expect(tracker.hasUnsavedChanges()).toBe(false);
  });

  it('reports no unsaved changes when an edit is reverted by hand', () => {
    provider.typeText('!');
    edit(() => text().delete(5, 1));

    expect(tracker.hasUnsavedChanges()).toBe(false);
  });

  it('reports a changed attribute whose value is not a string, and none once it is changed back', () => {
    setLevel(1);
    provider.acknowledge();

    setLevel(2);
    expect(tracker.hasUnsavedChanges()).toBe(true);

    setLevel(1);
    expect(tracker.hasUnsavedChanges()).toBe(false);
  });

  it('counts edits of collaborators as saved while own edits are pending', () => {
    const undoManager = new Y.UndoManager(fragment(), { captureTimeout: 0 });
    provider.typeText();
    provider.receiveFromServer((doc) => writeParagraph(doc, 'From a collaborator'));

    undoManager.undo();

    expect(tracker.hasUnsavedChanges()).toBe(false);
  });

  it('reports content restored from the local cache before the first sync', () => {
    startWithNewProvider();
    writeParagraph(provider.document, 'Cached');
    track();

    expect(tracker.hasUnsavedChanges()).toBe(true);
  });

  it('counts content that was already synced when tracking starts as saved', () => {
    tracker.destroy();
    track();

    expect(tracker.hasUnsavedChanges()).toBe(false);
  });

  it('compares a root type that is first read after an earlier check', () => {
    startWithNewProvider();
    track();
    provider.receiveFromServer((doc) => writeParagraph(doc, 'Saved'));
    provider.acknowledge();
    expect(tracker.hasUnsavedChanges()).toBe(false);

    provider.typeText();
    edit(() => text().delete(5, 5));

    expect(tracker.hasUnsavedChanges()).toBe(false);
  });

  it('stops following the provider once destroyed', () => {
    tracker.destroy();

    expect(provider.listenerCount).toBe(0);
  });
});
