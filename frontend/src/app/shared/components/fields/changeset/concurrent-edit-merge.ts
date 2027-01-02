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

import { HalResource } from 'core-app/features/hal/resources/hal-resource';

/**
 * Attributes the server derives from each other. Another user's change to one of them
 * conflicts with a local change to any attribute of the same group.
 */
export const LINKED_ATTRIBUTES:readonly (readonly string[])[] = [
  ['startDate', 'dueDate', 'date', 'duration', 'scheduleManually', 'ignoreNonWorkingDays', 'parent'],
  ['estimatedTime', 'remainingTime', 'percentageDone', 'status'],
];

/**
 * Attributes that change the form and the meaning of other attributes:
 * another user's change to them always conflicts.
 */
export const ALWAYS_COMPARED_ATTRIBUTES:readonly string[] = ['project', 'type'];

function comparableValue(resource:HalResource, key:string):string {
  const source = resource.$source as { _links?:Record<string, unknown> } & Record<string, unknown>;
  const link = source._links?.[key];
  if (link !== undefined) {
    const links = Array.isArray(link) ? link : [link];
    return JSON.stringify(links.map((l) => (l as { href?:string|null }|null)?.href ?? null));
  }

  const value = source[key];
  // Formattable text: compare the raw text, the rendered HTML can differ without an edit.
  if (value && typeof value === 'object' && 'raw' in value) {
    return JSON.stringify(value.raw);
  }

  return JSON.stringify(value ?? null);
}

/**
 * The attributes to compare between the version a change started from and the current one:
 * the changed attributes, the attributes linked to them and the always compared ones.
 */
export function attributesToCompare(changedAttributes:string[]):string[] {
  const keys = new Set<string>([...changedAttributes, ...ALWAYS_COMPARED_ATTRIBUTES]);
  LINKED_ATTRIBUTES.forEach((group) => {
    if (group.some((key) => keys.has(key))) {
      group.forEach((key) => keys.add(key));
    }
  });

  return [...keys];
}

/**
 * The given attributes whose value differs between the two versions of a resource.
 */
export function attributesChangedSince(original:HalResource, current:HalResource, keys:string[]):string[] {
  return keys.filter((key) => comparableValue(original, key) !== comparableValue(current, key));
}
