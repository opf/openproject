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

import { mirrorAnchoredPosition } from './init-rtl';

describe('mirrorAnchoredPosition', () => {
  class AnchoredStub extends HTMLElement {
    get align() { return this.getAttribute('align') ?? 'start'; }

    get side() { return this.getAttribute('side') ?? 'outside-bottom'; }
  }

  customElements.define('anchored-position-rtl-stub', AnchoredStub);
  mirrorAnchoredPosition(AnchoredStub);

  function buildOverlay(dir:string, attributes:Record<string, string> = {}) {
    const overlay = document.createElement('anchored-position-rtl-stub') as AnchoredStub;
    Object.entries({ dir, ...attributes }).forEach(([name, value]) => overlay.setAttribute(name, value));
    document.body.append(overlay);
    onTestFinished(() => overlay.remove());
    return overlay;
  }

  it('keeps the placement in left-to-right documents', () => {
    const overlay = buildOverlay('ltr', { side: 'outside-right' });

    expect(overlay.align).toBe('start');
    expect(overlay.side).toBe('outside-right');
  });

  it.each(['outside-top', 'outside-bottom', 'inside-top', 'inside-bottom'])('mirrors the alignment of %s overlays in right-to-left documents', (side) => {
    const overlay = buildOverlay('rtl', { side });

    expect(overlay.align).toBe('end');
    expect(overlay.side).toBe(side);
  });

  it('mirrors only the side of overlays next to their anchor in right-to-left documents', () => {
    const overlay = buildOverlay('rtl', { side: 'outside-right' });

    expect(overlay.align).toBe('start');
    expect(overlay.side).toBe('outside-left');
  });

  it('keeps centered and vertical placement in right-to-left documents', () => {
    const overlay = buildOverlay('rtl', { align: 'center', side: 'outside-top' });

    expect(overlay.align).toBe('center');
    expect(overlay.side).toBe('outside-top');
  });
});
