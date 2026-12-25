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

/** Where a passage is within a text. Whitespace is left out of `position`, and ignored when comparing. */
export interface TextAnchor {
  quote:string;
  prefix:string;
  suffix:string;
  position:number;
}

interface Passage {
  start:number;
  end:number;
}

const BLOCKS = 'p, li, td, th, pre, blockquote, div, h1, h2, h3, h4, h5, h6';
const IGNORED = 'button, script, style';
const MIN_CONTEXT = 8;
// The editor puts it next to elements to have a place for the cursor.
const CURSOR_FILLER = '\u2060';

const withoutSpaces = (text:string) => text.replace(/\s+/g, '');

function commonLength(a:string, b:string, at:(text:string, index:number) => string):number {
  let length = 0;
  while (length < a.length && length < b.length && at(a, length) === at(b, length)) { length += 1; }

  return length;
}

const commonStart = (a:string, b:string) => commonLength(a, b, (text, index) => text[index]);
const commonEnd = (a:string, b:string) => commonLength(a, b, (text, index) => text[text.length - 1 - index]);

/** The text of an element without whitespace, and where in the document each character is. */
export class TextIndex {
  private text = '';
  private readonly positions:{ node:Text; offset:number }[] = [];
  private readonly spaced = new Set<number>();

  constructor(root:Element) {
    const walker = document.createTreeWalker(root, NodeFilter.SHOW_TEXT);
    let block:Element|null = null;

    for (let node = walker.nextNode() as Text|null; node; node = walker.nextNode() as Text|null) {
      const parent = node.parentElement!;
      if (parent.closest(IGNORED)) { continue; }

      const nodeBlock = parent.closest(BLOCKS);
      this.add(node, nodeBlock !== block);
      block = nodeBlock;
    }
  }

  anchorFor(range:Range, contextLength:number):TextAnchor|null {
    const start = this.positions.findIndex(({ node, offset }) => range.comparePoint(node, offset) >= 0);
    if (start < 0) { return null; }

    const behind = this.positions.findIndex(({ node, offset }) => range.comparePoint(node, offset + 1) > 0);
    const end = behind < 0 ? this.positions.length : behind;
    if (end <= start) { return null; }

    return {
      quote: this.readable(start, end),
      prefix: this.text.slice(Math.max(0, start - contextLength), start),
      suffix: this.text.slice(end, end + contextLength),
      position: start,
    };
  }

  equals(other:TextIndex):boolean {
    return this.text === other.text;
  }

  contains(quote:string):boolean {
    return this.text.includes(withoutSpaces(quote));
  }

  /** The passage's current place, or null when neither it nor its surroundings are left. */
  find(anchor:TextAnchor):Range|null {
    const passage = this.findQuote(anchor) ?? this.findBetweenContext(anchor);
    if (!passage) { return null; }

    const range = document.createRange();
    const first = this.positions[passage.start];
    const last = this.positions[passage.end - 1];
    range.setStart(first.node, first.offset);
    range.setEnd(last.node, last.offset + 1);

    return range;
  }

  private add(node:Text, startsBlock:boolean):void {
    let spaced = startsBlock;

    Array.from({ length: node.data.length }, (_, offset) => node.data[offset]).forEach((character, offset) => {
      if (character === CURSOR_FILLER) { return; }

      if (/\s/.test(character)) {
        spaced = true;
        return;
      }

      if (spaced) { this.spaced.add(this.text.length); }
      this.text += character;
      this.positions.push({ node, offset });
      spaced = false;
    });

    // Trailing whitespace separates this node from the next one.
    if (spaced) { this.spaced.add(this.text.length); }
  }

  private readable(start:number, end:number):string {
    return Array.from({ length: end - start }, (_, index) => start + index)
      .map((index) => (index > start && this.spaced.has(index) ? ' ' : '') + this.text[index])
      .join('');
  }

  private findQuote({ quote, prefix, suffix, position }:TextAnchor):Passage|null {
    const wanted = withoutSpaces(quote);
    if (!wanted) { return null; }

    const starts:number[] = [];
    for (let at = this.text.indexOf(wanted); at >= 0; at = this.text.indexOf(wanted, at + 1)) { starts.push(at); }

    const matchingContext = (start:number) => (
      commonEnd(this.text.slice(0, start), prefix) + commonStart(this.text.slice(start + wanted.length), suffix)
    );
    const [best] = starts
      .map((start) => ({ start, context: matchingContext(start), distance: Math.abs(start - position) }))
      .sort((a, b) => b.context - a.context || a.distance - b.distance);

    return best ? { start: best.start, end: best.start + wanted.length } : null;
  }

  private findBetweenContext({ quote, prefix, suffix }:TextAnchor):Passage|null {
    if (prefix.length < MIN_CONTEXT || suffix.length < MIN_CONTEXT) { return null; }

    const before = this.text.indexOf(prefix);
    if (before < 0) { return null; }

    const start = before + prefix.length;
    const end = this.text.indexOf(suffix, start);
    const longest = withoutSpaces(quote).length * 2 + MIN_CONTEXT;

    return end > start && end - start <= longest ? { start, end } : null;
  }
}
