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

interface VisibleRange {
  startIndex:number;
  endIndex:number;
  count:number;
}

export function bufferedRangeExtractor(minBuffer:number, maxBuffer:number) {
  let indexes:number[] = [];

  return ({ startIndex, endIndex, count }:VisibleRange):number[] => {
    const first = indexes[0] ?? 0;
    const last = indexes.at(-1) ?? -1;
    const above = startIndex - first;
    const below = last - endIndex;
    const refillAbove = first > 0 && above < minBuffer;
    const refillBelow = last < count - 1 && below < minBuffer;

    if (last < count && !refillAbove && !refillBelow && above + below <= 2 * maxBuffer) {
      return indexes;
    }

    const start = Math.max(0, startIndex - (refillAbove ? maxBuffer : minBuffer));
    const end = Math.min(count - 1, endIndex + (refillAbove ? minBuffer : maxBuffer));
    indexes = Array.from({ length: end - start + 1 }, (_, i) => start + i);
    return indexes;
  };
}
