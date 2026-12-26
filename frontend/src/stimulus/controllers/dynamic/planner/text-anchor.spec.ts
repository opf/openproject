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

import { TextIndex } from './text-anchor';

describe('TextIndex', () => {
  let root:HTMLElement;

  beforeEach(() => {
    root = document.createElement('div');
    document.body.append(root);
  });

  afterEach(() => root.remove());

  function anchorOf(html:string, from:string, to = from) {
    root.innerHTML = html;
    const nodes:Text[] = [];
    const walker = document.createTreeWalker(root, NodeFilter.SHOW_TEXT);
    while (walker.nextNode()) { nodes.push(walker.currentNode as Text); }
    const first = nodes.find((node) => node.data.includes(from))!;
    const last = nodes.find((node) => node.data.includes(to))!;
    const range = document.createRange();
    range.setStart(first, first.data.indexOf(from));
    range.setEnd(last, last.data.indexOf(to) + to.length);

    return new TextIndex(root).anchorFor(range, 64)!;
  }

  function found(html:string, anchor:ReturnType<typeof anchorOf>) {
    root.innerHTML = html;

    return new TextIndex(root).find(anchor);
  }

  it('describes a passage with its surroundings', () => {
    expect(anchorOf('<p>The launch date is missing here.</p>', 'date is missing')).toEqual({
      quote: 'date is missing',
      prefix: 'Thelaunch',
      suffix: 'here.',
      position: 9,
    });
  });

  it('separates paragraphs and formatted words in the quote', () => {
    const anchor = anchorOf('<p>Ask <strong>Maya</strong> today</p><p>or tomorrow</p>', 'Ask', 'or');

    expect(anchor.quote).toBe('Ask Maya today or');
  });

  it('finds a passage across formatting', () => {
    const anchor = anchorOf('<p>Ask <strong>Maya</strong> today</p>', 'Ask', 'today');

    expect(found('<p>First, ask. Ask Maya <em>to</em>day</p>', anchor)?.toString()).toBe('Ask Maya today');
  });

  it('tells repeated passages apart by their surroundings', () => {
    const anchor = anchorOf('<p>first call Maya</p><p id="b">second <b>call</b> Maya</p>', 'call', 'call');
    const second = { ...anchor, prefix: 'firstcallMayasecond', position: 19 };

    expect(found('<p>new</p><p>first call Maya</p><p id="b">second call Maya</p>', second)?.startContainer.parentElement?.id)
      .toBe('b');
  });

  it('finds a reworded passage between unchanged surroundings', () => {
    const anchor = anchorOf('<p>We know that the launch date is missing in the plan.</p>', 'launch date is missing');

    expect(found('<p>We know that the start date is unclear in the plan.</p>', anchor)?.toString())
      .toBe('start date is unclear');
  });

  it('finds nothing once the passage and its surroundings are gone', () => {
    const anchor = anchorOf('<p>We know that the launch date is missing in the plan.</p>', 'launch date is missing');

    expect(found('<p>All dates are set.</p>', anchor)).toBeNull();
  });

  it('ignores the filler the editor puts next to elements', () => {
    const anchor = anchorOf('<p>The launch date is missing.</p>', 'launch date');

    expect(found('<p>The launch\u2060\u2060 date is missing.</p>', anchor)?.toString()).toContain('date');
    expect(new TextIndex(root).contains('launch date')).toBe(true);
  });

  it('ignores a selection without text', () => {
    root.innerHTML = '<p>One</p> <p>Two</p>';
    const range = document.createRange();
    range.setStart(root.childNodes[1], 0);
    range.setEnd(root.childNodes[1], 1);

    expect(new TextIndex(root).anchorFor(range, 64)).toBeNull();
  });
});
