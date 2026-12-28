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

import { attachClosestEdge } from '@atlaskit/pragmatic-drag-and-drop-hitbox/closest-edge/attach-closest-edge';
import { extractClosestEdge } from '@atlaskit/pragmatic-drag-and-drop-hitbox/closest-edge/extract-closest-edge';
import { type Edge } from '@atlaskit/pragmatic-drag-and-drop-hitbox/types';
import { reorderWithEdge } from '@atlaskit/pragmatic-drag-and-drop-hitbox/util/reorder-with-edge';

export { attachClosestEdge, extractClosestEdge };
export type { Edge };

export type SortableAxis = 'vertical'|'horizontal';

// Reorders by item identity and the target's closest edge; indices are
// resolved fresh from `list`, never carried in the payload. Returns the
// original reference for an unknown id or a no-op, so callers can detect
// no-change via `===`.
export function reorderById<T>({
  list,
  getId,
  sourceId,
  targetId,
  closestEdge,
  axis,
}:{
  list:T[];
  getId:(item:T) => string;
  sourceId:string;
  targetId:string|null;
  closestEdge:Edge|null;
  axis:SortableAxis;
}):T[] {
  if (targetId === null) {
    const startIndex = list.findIndex((item) => getId(item) === sourceId);
    if (startIndex === -1 || startIndex === list.length - 1) {
      return list;
    }
    const appended = [...list];
    const [moved] = appended.splice(startIndex, 1);
    appended.push(moved);
    return appended;
  }

  const startIndex = list.findIndex((item) => getId(item) === sourceId);
  const indexOfTarget = list.findIndex((item) => getId(item) === targetId);

  if (startIndex === -1 || indexOfTarget === -1) {
    return list;
  }

  const reordered = reorderWithEdge({
    list,
    startIndex,
    indexOfTarget,
    closestEdgeOfTarget: closestEdge,
    axis,
  });

  const isSameOrder = reordered.length === list.length
    && reordered.every((item, index) => item === list[index]);

  return isSameOrder ? list : reordered;
}
