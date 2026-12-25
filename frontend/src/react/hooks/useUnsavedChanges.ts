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
import { UnsavedChangesTracker } from 'core-stimulus/services/documents/unsaved-changes-tracker';
import { useEffect, useRef, useState } from 'react';

function useUnsavedChanges(provider:HocuspocusProvider, offlineMode:boolean):boolean {
  const trackerRef = useRef<UnsavedChangesTracker|null>(null);
  const [unsavedChanges, setUnsavedChanges] = useState(false);

  useEffect(() => {
    const tracker = new UnsavedChangesTracker(provider);
    trackerRef.current = tracker;

    return () => {
      tracker.destroy();
      trackerRef.current = null;
    };
  }, [provider]);

  useEffect(() => {
    const tracker = trackerRef.current;
    if (!offlineMode || !tracker) {
      setUnsavedChanges(false);
      return undefined;
    }

    const check = () => setUnsavedChanges(tracker.hasUnsavedChanges());
    check();

    provider.document.on('update', check);
    return () => provider.document.off('update', check);
  }, [provider, offlineMode]);

  return unsavedChanges;
}

export { useUnsavedChanges };
