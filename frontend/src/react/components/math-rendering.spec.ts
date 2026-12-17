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

import { BlockNoteEditor, BlockNoteSchema } from '@blocknote/core';
import { createReactInlineMathSpec, createReactMathBlockSpec, latexToHTMLString } from '@blocknote/math-block';

const maliciousLatex = [
  '\\href{javascript:alert(1)}{click me}',
  '\\text{<script>alert(1)</script>}',
  '\\text{<img src=x onerror=alert(1)>}',
];

function unsafeElements(html:string) {
  const elements = Array.from(new DOMParser().parseFromString(html, 'text/html').body.querySelectorAll('*'));

  return elements
    .filter((element) => ['script', 'img', 'a'].includes(element.localName)
      || Array.from(element.attributes).some((attribute) => attribute.name.startsWith('on')
        || /^\s*javascript:/i.test(attribute.value)))
    .map((element) => element.outerHTML);
}

describe('math rendering', () => {
  describe.each(maliciousLatex)('with %s', (latex) => {
    it('renders the editor preview of a math block without executable content', () => {
      expect(unsafeElements(latexToHTMLString(latex).htmlString)).toEqual([]);
    });

    it('renders the editor preview of inline math without executable content', () => {
      expect(unsafeElements(latexToHTMLString(latex, true).htmlString)).toEqual([]);
    });

    it('copies math as HTML without executable content', () => {
      const schema = BlockNoteSchema.create().extend({
        blockSpecs: { mathBlock: createReactMathBlockSpec() },
        inlineContentSpecs: { math: createReactInlineMathSpec() },
      });
      const editor = BlockNoteEditor.create({ schema });

      const html = editor.blocksToHTMLLossy([
        { type: 'mathBlock', content: latex },
        { type: 'paragraph', content: ['Inline ', { type: 'math', content: latex }] },
      ]);

      expect(html).toContain('<math');
      expect(unsafeElements(html)).toEqual([]);
    });
  });
});
