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

import { renderHook } from '@testing-library/react';
import { useConnectionEvents } from './useConnectionEvents';

const EVENTS = ['documents:connection-error', 'documents:editor-blocked', 'documents:connection-recovery'];

interface ConnectionState {
  offlineMode:boolean;
  blockingOffline:boolean;
  sessionEnded?:boolean;
}

describe('useConnectionEvents', () => {
  let dispatched:string[];

  let blockedReasons:string[];

  const record = (event:Event) => {
    dispatched.push(event.type);

    if (event.type === 'documents:editor-blocked') {
      blockedReasons.push((event as CustomEvent<{ reason:string }>).detail.reason);
    }
  };

  const render = (initial:ConnectionState) => {
    return renderHook((state:ConnectionState) => useConnectionEvents({ sessionEnded: false, ...state }), { initialProps: initial });
  };

  beforeEach(() => {
    dispatched = [];
    blockedReasons = [];
    EVENTS.forEach((type) => window.addEventListener(type, record));
  });

  afterEach(() => {
    EVENTS.forEach((type) => window.removeEventListener(type, record));
  });

  it('dispatches nothing on the first render while online', () => {
    render({ offlineMode: false, blockingOffline: false });

    expect(dispatched).toEqual([]);
  });

  it('reports an error, then the block, then the recovery for an unverified document', () => {
    const { rerender } = render({ offlineMode: false, blockingOffline: false });

    rerender({ offlineMode: true, blockingOffline: true });
    rerender({ offlineMode: false, blockingOffline: false });

    expect(dispatched).toEqual([
      'documents:connection-error',
      'documents:editor-blocked',
      'documents:connection-recovery',
    ]);
  });

  it('never reports a block for soft offline', () => {
    const { rerender } = render({ offlineMode: false, blockingOffline: false });

    rerender({ offlineMode: true, blockingOffline: false });
    rerender({ offlineMode: false, blockingOffline: false });

    expect(dispatched).toEqual(['documents:connection-error', 'documents:connection-recovery']);
  });

  it('reports the block without a second error when soft offline turns blocking', () => {
    const { rerender } = render({ offlineMode: false, blockingOffline: false });

    rerender({ offlineMode: true, blockingOffline: false });
    rerender({ offlineMode: true, blockingOffline: true });

    expect(dispatched).toEqual(['documents:connection-error', 'documents:editor-blocked']);
  });

  it('reports an unavailable server as the reason for a block', () => {
    const { rerender } = render({ offlineMode: false, blockingOffline: false });

    rerender({ offlineMode: true, blockingOffline: true });

    expect(blockedReasons).toEqual(['unavailable']);
  });

  it('reports an ended session as the reason for a block', () => {
    const { rerender } = render({ offlineMode: false, blockingOffline: false });

    rerender({ offlineMode: true, blockingOffline: true, sessionEnded: true });

    expect(blockedReasons).toEqual(['session_ended']);
  });

  it('reports the ended session when it ends while the editor is already blocked', () => {
    const { rerender } = render({ offlineMode: false, blockingOffline: false });

    rerender({ offlineMode: true, blockingOffline: true });
    rerender({ offlineMode: true, blockingOffline: true, sessionEnded: true });

    expect(blockedReasons).toEqual(['unavailable', 'session_ended']);
  });
});
