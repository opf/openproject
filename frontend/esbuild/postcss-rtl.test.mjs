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

test('keeps the winner of repeated declarations', () => {
  assert.equal(
    transform('a { left: 0; right: 1px; left: 1px; right: 0 }'),
    'a:where(:dir(ltr)) { left: 0; right: 1px; left: 1px; right: 0 } a:where(:dir(rtl)) { right: 0; left: 1px; right: 1px; left: 0 }',
  );
});

test('keeps the order of a longhand after a moved shorthand', () => {
  assert.equal(
    transform('a { padding-left: 1px; padding: 2px; padding-top: 3px }'),
    'a:where(:dir(ltr)) { padding-left: 1px; padding: 2px; padding-top: 3px } a:where(:dir(rtl)) { padding-right: 1px; padding: 2px; padding-top: 3px }',
  );
});

test('keeps the order of physical and logical declarations', () => {
  assert.equal(
    transform('a { margin-left: 1px; margin-inline: 0; margin-top: 2px }'),
    'a:where(:dir(ltr)) { margin-left: 1px; margin-inline: 0; margin-top: 2px } a:where(:dir(rtl)) { margin-right: 1px; margin-inline: 0; margin-top: 2px }',
  );
});

test('leaves declarations that overlap no mirrored one in place', () => {
  assert.equal(
    transform('a { border-left: 0; border-top-color: red; left: 1px; top: 0 }'),
    'a { border-top-color: red; top: 0 } a:where(:dir(ltr)) { border-left: 0; left: 1px } a:where(:dir(rtl)) { border-right: 0; right: 1px }',
  );
});

test('keeps the order of declarations around nested rules', () => {
  assert.equal(
    transform('a { left: 0; padding: 1px; padding-left: 2px; @media print { left: 1px } left: 3px }'),
    'a { padding: 1px; &:where(:dir(ltr)) { left: 0; padding-left: 2px } &:where(:dir(rtl)) { right: 0; padding-right: 2px } '
      + '@media print { &:where(:dir(ltr)) { left: 1px } &:where(:dir(rtl)) { right: 1px } } &:where(:dir(ltr)) { left: 3px } &:where(:dir(rtl)) { right: 3px } }',
  );
});

test('scopes the element rather than its pseudo-element', () => {
  assert.match(transform('.a > .b:hover::before { left: 0 }'), /\.a > \.b:hover:where\(:dir\(rtl\)\)::before \{ right: 0 \}/);
});

test('ignores rules that already handle the direction', () => {
  const css = '[dir="rtl"] a { left: 0 }';
  assert.equal(transform(css), css);
});

test('mirrors horizontal keyframes and the animations that use them', () => {
  assert.equal(
    transform('@keyframes in { from { transform: translateX(100%) } } a { animation: 1s in } b { animation-name: fade, in }'),
    '@keyframes in { from { transform: translateX(100%) } }@keyframes in-rtl { from { transform: translateX(-100%) } } '
      + 'a:where(:dir(ltr)) { animation: 1s in } a:where(:dir(rtl)) { animation: 1s in-rtl } '
      + 'b:where(:dir(ltr)) { animation-name: fade, in } b:where(:dir(rtl)) { animation-name: fade, in-rtl }',
  );
});

test('ignores symmetric keyframes and explicit directions', () => {
  const css = '@keyframes a { from { top: 0 } } b { direction: ltr; animation: a 1s }';
  assert.equal(transform(css), css);
});

test('ignores configured files', () => {
  const css = 'a { left: 0 }';
  assert.equal(transform(css, { ignore: ['/vendor/'] }, '/src/vendor/a.css'), css);
});
