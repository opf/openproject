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
import type { Doc } from 'yjs';
import { vi } from 'vitest';

import { LiveCollaborationManager } from './live-collaboration-helpers';

describe('LiveCollaborationManager', () => {
  const providers:HocuspocusProvider[] = [];
  const listeners:((provider:HocuspocusProvider) => void)[] = [];

  function stubProvider():HocuspocusProvider {
    const provider = { destroy: vi.fn() } as unknown as HocuspocusProvider;
    providers.push(provider);
    return provider;
  }

  function stubDoc():Doc {
    return { destroy: vi.fn() } as unknown as Doc;
  }

  afterEach(() => {
    listeners.splice(0).forEach((listener) => LiveCollaborationManager.offReady(listener));
    providers.splice(0).forEach((provider) => LiveCollaborationManager.destroyIfOwner(provider));
  });

  describe('when a session ends and the next one starts', () => {
    it('tells listeners from the ended session about the new provider', () => {
      const oldProvider = stubProvider();
      const newProvider = stubProvider();
      const listener = vi.fn();
      listeners.push(listener);

      LiveCollaborationManager.initializeYjsProvider(oldProvider, stubDoc(), 'document-1');
      LiveCollaborationManager.onReady(listener);
      LiveCollaborationManager.destroyIfOwner(oldProvider);
      LiveCollaborationManager.initializeYjsProvider(newProvider, stubDoc(), 'document-1');

      expect(listener).toHaveBeenLastCalledWith(newProvider);
    });
  });
});
