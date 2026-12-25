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

import assert from 'node:assert/strict';
import { test } from 'node:test';
import postcss from 'postcss';
import rtl from './postcss-rtl.cjs';

const transform = (css, options, from = 'app.css') => postcss([rtl(options)]).process(css, { from }).css
  .replace(/\s+/g, ' ')
  .replace(/([^ ])}/g, '$1 }');

test('moves physical declarations into siblings scoped by direction', () => {
  assert.equal(
    transform('a { color: red; margin-left: 1px }'),
    'a { color: red } a:where(:dir(ltr)) { margin-left: 1px } a:where(:dir(rtl)) { margin-right: 1px }',
  );
});

test('leaves symmetric and logical declarations alone', () => {
  const css = 'a { margin: 0 1px; padding-inline-start: 2px; left: 0; right: 0 }';
  assert.equal(transform(css), css);
});

test('keeps the order of a shorthand and its longhand', () => {
  assert.equal(
    transform('a { margin-left: 1px; margin: 0 }'),
    'a:where(:dir(ltr)) { margin-left: 1px; margin: 0 } a:where(:dir(rtl)) { margin-right: 1px; margin: 0 }',
  );
});

test('scopes the element rather than its pseudo-element', () => {
  assert.match(transform('.a > .b:hover::before { left: 0 }'), /\.a > \.b:hover:where\(:dir\(rtl\)\)::before \{ right: 0 \}/);
});

test('ignores rules that already handle the direction', () => {
  const css = '[dir="rtl"] a { left: 0 }';
  assert.equal(transform(css), css);
});

test('ignores keyframes and explicit directions', () => {
  const css = '@keyframes a { from { left: 0 } } b { direction: ltr }';
  assert.equal(transform(css), css);
});

test('ignores configured files', () => {
  const css = 'a { left: 0 }';
  assert.equal(transform(css, { ignore: ['/vendor/'] }, '/src/vendor/a.css'), css);
});
