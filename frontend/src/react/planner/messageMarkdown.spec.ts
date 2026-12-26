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

import { toEditableBlocks, toExportableBlocks } from './messageMarkdown';

describe('toExportableBlocks', () => {
  const styled = (text:string, styles = {}) => ({ type: 'text', text, styles });
  const workPackage = (props:object) => ({ type: 'openProjectWorkPackageInline', props });
  const convert = (block:unknown) => toExportableBlocks([block])[0];

  it('links work packages with the macro of the same size', () => {
    const content = [
      workPackage({ wpid: '12', size: 'xxs', displayId: '12' }),
      workPackage({ wpid: '12', size: 'xs', displayId: 'PROJ-7' }),
      workPackage({ wpid: '12', size: 's', displayId: '' }),
      workPackage({ wpid: '', size: 's' }),
    ];

    expect(convert({ type: 'paragraph', content })).toEqual({
      type: 'paragraph', content: ['#12', '##PROJ-7', '###12', ''].map((text) => styled(text)),
    });

    expect(convert({ type: 'openProjectWorkPackageBlock', props: { wpid: 12, size: 'm' } })).toEqual({
      type: 'paragraph', content: [styled('###12')],
    });
  });

  it('shows attributes of work packages with their macros', () => {
    const props = { wpid: '12', displayId: 'PROJ-7', attribute: 'dueDate', display: 'both' };
    const macros = 'workPackageLabel:PROJ-7:"dueDate": workPackageValue:PROJ-7:"dueDate"';

    expect(convert({ type: 'paragraph', content: [{ type: 'openProjectWorkPackageAttributeInline', props }] })).toEqual({
      type: 'paragraph', content: [styled(macros)],
    });
  });

  it('mentions people, wherever they are', () => {
    const mention = { type: 'mention', props: { userId: '5', name: 'Kim "K" <b>' } };
    const label = '@Kim &quot;K&quot; &lt;b&gt;';
    const tag = `<mention class="mention" data-id="5" data-type="user" data-text="${label}">${label}</mention>`;

    expect(convert({ type: 'quote', content: [], children: [{ type: 'paragraph', content: [mention] }] })).toEqual({
      type: 'quote', content: [], children: [{ type: 'paragraph', content: [styled(tag)] }],
    });
  });

  it('keeps angle brackets as text, except in code', () => {
    const code = { type: 'codeBlock', content: [styled('<a>')] };

    expect(convert(code)).toEqual(code);

    expect(convert({ type: 'paragraph', content: [styled('<a>'), styled('<a>', { code: true })] })).toEqual({
      type: 'paragraph', content: [styled('&lt;a>'), styled('<a>', { code: true })],
    });
  });
});

describe('toEditableBlocks', () => {
  const text = (value:string, styles = {}) => ({ type: 'text', text: value, styles });
  const convert = (...content:unknown[]) => (toEditableBlocks([{ type: 'paragraph', content }])[0]).content;
  const link = (id:string, size:string) => ({ type: 'openProjectWorkPackageInline', props: { wpid: id, displayId: id, size } });

  it('links the work packages that macros name', () => {
    expect(convert(text('See #12, ##PROJ-7 and ###3.'))).toEqual([
      text('See '), link('12', 'xxs'), text(', '), link('PROJ-7', 'xs'), text(' and '), link('3', 's'), text('.'),
    ]);
  });

  it('shows the attributes that macros name', () => {
    expect(convert(text('workPackageValue:12:"dueDate" workPackageLabel:PROJ-7:status'))).toEqual([
      { type: 'openProjectWorkPackageAttributeInline', props: { wpid: '12', displayId: '12', attribute: 'dueDate', display: 'value' } },
      text(' '),
      { type: 'openProjectWorkPackageAttributeInline', props: { wpid: 'PROJ-7', displayId: 'PROJ-7', attribute: 'status', display: 'label' } },
    ]);
  });

  it('leaves other texts, code and links alone', () => {
    const content = [text('C# 12, a#12, ####5 and #todo'), text('#12', { code: true }), { type: 'link', href: '/', content: [text('#12')] }];

    expect(convert(...content)).toEqual(content);
  });

  it('gives back the same macros', () => {
    const source = 'Ask #12 about ##PROJ-7, workPackageValue:12:"dueDate"';
    const exported = toExportableBlocks(toEditableBlocks([{ type: 'paragraph', content: [text(source)] }]))[0];

    expect(exported.content.map((node:{ text?:string }) => node.text).join('')).toEqual(source);
  });
});
