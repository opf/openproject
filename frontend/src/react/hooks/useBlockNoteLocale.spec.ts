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
import { locales as diagramLocales } from '@blocknote/diagram-block';
import { locales as mathLocales } from '@blocknote/math-block';
import {
  useBlockNoteLocale,
} from './useBlockNoteLocale';

describe('useBlockNoteLocale', () => {
  it('returns a matching BlockNote locale when one exists', () => {
    const { result } = renderHook(() => useBlockNoteLocale('de'));

    expect(result.current.localeString).toBe('de');
    expect(result.current.localeDictionary).toBeDefined();
  });

  it('falls back to English for unsupported locales', () => {
    const { result } = renderHook(() => useBlockNoteLocale('xx-unsupported'));

    expect(result.current.localeString).toBe('en');
    expect(result.current.localeDictionary).toBeDefined();
  });

  it('includes the math strings of the same locale', () => {
    const { result } = renderHook(() => useBlockNoteLocale('de'));

    expect(result.current.localeDictionary.math).toBe(mathLocales.de);
  });

  it('falls back to the English math strings for a locale the math block does not translate', () => {
    const { result } = renderHook(() => useBlockNoteLocale('tr'));

    expect(result.current.localeString).toBe('tr');
    expect(result.current.localeDictionary.math).toBe(mathLocales.en);
  });

  it('includes the diagram strings of the same locale', () => {
    const { result } = renderHook(() => useBlockNoteLocale('de'));

    expect(result.current.localeDictionary.diagram).toBe(diagramLocales.de);
  });

  it('falls back to the English diagram strings for a locale the diagram block does not translate', () => {
    const { result } = renderHook(() => useBlockNoteLocale('tr'));

    expect(result.current.localeString).toBe('tr');
    expect(result.current.localeDictionary.diagram).toBe(diagramLocales.en);
  });
});
