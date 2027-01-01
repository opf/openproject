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

import { isRtl } from 'core-common/text-direction';

type AnchoredPosition = HTMLElement & { side:string };
type Constructor = CustomElementConstructor & { prototype:HTMLElement };

function mirrorGetter(
  prototype:object,
  name:string,
  mirror:Record<string, string>,
  applies:(element:AnchoredPosition) => boolean = () => true,
) {
  const descriptor = Object.getOwnPropertyDescriptor(prototype, name);
  if (!descriptor?.get) return;

  Object.defineProperty(prototype, name, {
    ...descriptor,
    get(this:AnchoredPosition) {
      const value = descriptor.get!.call(this) as string;
      return isRtl(this) && applies(this) ? mirror[value] ?? value : value;
    },
  });
}

/**
 * Primer's anchored-position aligns overlays to physical sides only. Mirror them in right-to-left
 * documents, so that a menu aligned to the start of its button opens towards the end of the line.
 * Next to its anchor, an overlay is aligned vertically, which is the same in both directions.
 */
export function mirrorAnchoredPosition({ prototype }:Constructor) {
  mirrorGetter(prototype, 'align', { start: 'end', end: 'start' }, ({ side }) => /-(top|bottom)$/.test(side));
  mirrorGetter(prototype, 'side', {
    'inside-left': 'inside-right',
    'inside-right': 'inside-left',
    'outside-left': 'outside-right',
    'outside-right': 'outside-left',
  });
}

void customElements.whenDefined('anchored-position').then(mirrorAnchoredPosition);
