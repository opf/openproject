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

import { act, renderHook } from '@testing-library/react';
import {
  documentStore,
  FakeHocuspocusProvider,
  writeParagraph,
} from 'core-stimulus/services/documents/testing/fake-hocuspocus-provider';
import * as Y from 'yjs';
import { useUnsavedChanges } from './useUnsavedChanges';

describe('useUnsavedChanges', () => {
  let provider:FakeHocuspocusProvider;

  const typeText = () => provider.typeText();

  const render = (offlineMode:boolean) => renderHook(
    (offline:boolean) => useUnsavedChanges(provider.asProvider, offline),
    { initialProps: offlineMode },
  );

  beforeEach(() => {
    provider = new FakeHocuspocusProvider();
    provider.receiveFromServer((doc) => writeParagraph(doc, 'Saved'));
    provider.acknowledge();
  });

  it('follows edits and their undo while offline', () => {
    const { result } = render(true);
    const undoManager = new Y.UndoManager(documentStore(provider.document));

    act(typeText);
    expect(result.current).toBe(true);

    act(() => { undoManager.undo(); });
    expect(result.current).toBe(false);
  });

  it('reports edits made before the connection was lost', () => {
    const { result, rerender } = render(false);

    act(typeText);
    expect(result.current).toBe(false);

    rerender(true);
    expect(result.current).toBe(true);
  });

  it('clears the report when back online', () => {
    const { result, rerender } = render(true);
    act(typeText);

    rerender(false);

    expect(result.current).toBe(false);
  });
});
