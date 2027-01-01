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

import { describe, expect, it } from 'vitest';
import { bufferedRangeExtractor } from './buffered-range-extractor';

describe('bufferedRangeExtractor', () => {
  it('holds the mounted window until a buffer runs low, then refills in that direction', () => {
    const extract = bufferedRangeExtractor(2, 5);
    const window = (startIndex:number, endIndex:number) => extract({ startIndex, endIndex, count: 100 });

    const first = window(0, 3);
    expect(first).toEqual([0, 1, 2, 3, 4, 5, 6, 7, 8]);
    expect(window(3, 6)).toBe(first);
    expect(window(4, 7)).toEqual([2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12]);
    expect(window(3, 6)).toEqual(first);
  });

  it('bounds the window after a jump, viewport shrink or item removal', () => {
    const extract = bufferedRangeExtractor(1, 2);
    extract({ startIndex: 0, endIndex: 20, count: 100 });
    expect(extract({ startIndex: 8, endIndex: 9, count: 100 })).toEqual([7, 8, 9, 10, 11]);
    expect(extract({ startIndex: 98, endIndex: 99, count: 100 })).toEqual([97, 98, 99]);
    expect(extract({ startIndex: 97, endIndex: 98, count: 99 })).toEqual([95, 96, 97, 98]);
    expect(extract({ startIndex: 0, endIndex: 0, count: 0 })).toEqual([]);
  });
});
