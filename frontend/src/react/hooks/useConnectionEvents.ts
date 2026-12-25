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

import { useEffect, useRef } from 'react';

interface ConnectionEventsState {
  offlineMode:boolean;
  blockingOffline:boolean;
  sessionEnded:boolean;
  unsavedChanges:boolean;
}

function useConnectionEvents({ offlineMode, blockingOffline, sessionEnded, unsavedChanges }:ConnectionEventsState) {
  const hadErrorRef = useRef(false);

  // Declared before the blocking effect so that the error event precedes the
  // blocked event when both start in the same render.
  useEffect(() => {
    if (offlineMode) {
      hadErrorRef.current = true;
      window.dispatchEvent(new CustomEvent('documents:connection-error'));
    } else if (hadErrorRef.current) {
      window.dispatchEvent(new CustomEvent('documents:connection-recovery'));
    }
  }, [offlineMode]);

  useEffect(() => {
    if (offlineMode) {
      window.dispatchEvent(new CustomEvent('documents:unsaved-changes', { detail: { unsavedChanges } }));
    }
  }, [offlineMode, unsavedChanges]);

  useEffect(() => {
    if (blockingOffline) {
      const reason = sessionEnded ? 'session_ended' : 'unavailable';
      window.dispatchEvent(new CustomEvent('documents:editor-blocked', { detail: { reason } }));
    }
  }, [blockingOffline, sessionEnded]);
}

export { useConnectionEvents };
