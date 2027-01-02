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

import { onTestFinished, vi } from 'vitest';
import {
  booleanAttributeOr,
  dateAttribute,
  enumAttribute,
  jsonAttribute,
  numberAttributeOr,
  stringAttribute,
} from './attribute-inputs';

describe('attribute input transforms', () => {
  describe('booleanAttributeOr', () => {
    it('falls back when the attribute is removed', () => {
      expect(booleanAttributeOr(true)(null)).toBe(true);
      expect(booleanAttributeOr(false)(undefined)).toBe(false);
    });

    it('treats a bare attribute as true and "false" as false', () => {
      expect(booleanAttributeOr(false)('')).toBe(true);
      expect(booleanAttributeOr(true)('')).toBe(true);
      expect(booleanAttributeOr(true)('false')).toBe(false);
    });

    it('passes typed booleans through', () => {
      expect(booleanAttributeOr(true)(false)).toBe(false);
      expect(booleanAttributeOr(false)(true)).toBe(true);
    });
  });

  describe('numberAttributeOr', () => {
    it('parses numeric strings and falls back on null', () => {
      expect(numberAttributeOr(0)('3')).toBe(3);
      expect(numberAttributeOr(0)(null)).toBe(0);
      expect(numberAttributeOr(7)(undefined)).toBe(7);
      expect(numberAttributeOr(0)(5)).toBe(5);
      expect(numberAttributeOr(7)('abc')).toBe(7);
    });
  });

  describe('stringAttribute', () => {
    it('returns the value or the fallback', () => {
      expect(stringAttribute('')(null)).toBe('');
      expect(stringAttribute('')('x')).toBe('x');
      expect(stringAttribute('d')(undefined)).toBe('d');
    });

    it('maps a removed attribute to undefined without a fallback', () => {
      expect(stringAttribute()(null)).toBeUndefined();
      expect(stringAttribute()(undefined)).toBeUndefined();
      expect(stringAttribute()('x')).toBe('x');
    });
  });

  describe('jsonAttribute', () => {
    const transform = jsonAttribute<{ id:number }|null>(null);

    it('parses JSON strings', () => {
      expect(transform('{"id":1}')).toEqual({ id: 1 });
    });

    it('passes typed values through by identity', () => {
      const value = { id: 2 };
      expect(transform(value)).toBe(value);
    });

    it('falls back on null', () => {
      expect(transform(null)).toBeNull();
    });

    it('falls back on an empty or blank attribute', () => {
      expect(transform('')).toBeNull();
      expect(transform('  ')).toBeNull();
    });

    it('logs a malformed value and falls back', () => {
      const consoleError = vi.spyOn(console, 'error').mockImplementation(() => {});
      onTestFinished(() => consoleError.mockRestore());

      expect(transform('{oops')).toBeNull();
      expect(consoleError).toHaveBeenCalledWith('Invalid JSON attribute value:', '{oops', expect.any(SyntaxError));
    });
  });

  describe('dateAttribute', () => {
    const transform = dateAttribute();

    it('parses date strings', () => {
      expect(transform('2026-11-30')).toEqual(new Date('2026-11-30'));
    });

    it('passes dates through by identity', () => {
      const value = new Date('2026-11-30');
      expect(transform(value)).toBe(value);
    });

    it('maps a removed, blank or invalid attribute to null', () => {
      expect(transform(null)).toBeNull();
      expect(transform(undefined)).toBeNull();
      expect(transform('')).toBeNull();
      expect(transform('  ')).toBeNull();
      expect(transform('not a date')).toBeNull();
    });
  });

  describe('enumAttribute', () => {
    const transform = enumAttribute(['full', 'constrained', ''] as const, 'full');

    it('passes allowed values through', () => {
      expect(transform('constrained')).toBe('constrained');
      expect(transform('')).toBe('');
    });

    it('falls back on unknown values and a removed attribute', () => {
      expect(transform('other')).toBe('full');
      expect(transform(null)).toBe('full');
      expect(transform(undefined)).toBe('full');
    });

    it('can fall back to undefined', () => {
      expect(enumAttribute(['all'] as const, undefined)('other')).toBeUndefined();
    });
  });
});
