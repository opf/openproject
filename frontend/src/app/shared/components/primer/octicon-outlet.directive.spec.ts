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

import { Component, signal } from '@angular/core';
import { TestBed } from '@angular/core/testing';
import {
  OcticonComponentType,
  PlusIconComponent,
  SVGSize,
  XIconComponent,
} from '@openproject/octicons-angular';
import { OcticonOutletDirective } from './octicon-outlet.directive';

@Component({
  imports: [OcticonOutletDirective],
  template: '<ng-container [opOcticonOutlet]="icon()" [size]="size()" [iconClass]="iconClass()" />',
})
class HostComponent {
  readonly icon = signal<OcticonComponentType|undefined>(PlusIconComponent);
  readonly size = signal<SVGSize>('small');
  readonly iconClass = signal<string|null|undefined>(undefined);
}

describe('OcticonOutletDirective', () => {
  const mount = async (configure:(host:HostComponent) => void = () => undefined) => {
    const fixture = TestBed.createComponent(HostComponent);
    configure(fixture.componentInstance);
    await fixture.whenStable();
    return fixture;
  };

  const svgs = (root:HTMLElement) => root.querySelectorAll('svg');
  const svg = (root:HTMLElement):SVGElement => {
    const el = root.querySelector('svg');
    if (!el) throw new Error('no svg rendered');
    return el;
  };
  const expectGlyph = (el:SVGElement) => {
    expect(el.querySelector('path')?.getAttribute('d')).toBeTruthy();
  };

  it('renders the icon at the small size by default', async () => {
    const fixture = await mount();
    const el = svg(fixture.nativeElement as HTMLElement);

    expect(el).toHaveAttribute('plus-icon');
    expect(el).toHaveClass('octicon', 'octicon-plus');
    expect(el.style.height).toBe('16px');
    expectGlyph(el);
  });

  it('applies size changes in place', async () => {
    const fixture = await mount();
    const before = svg(fixture.nativeElement as HTMLElement);

    fixture.componentInstance.size.set('xsmall');
    await fixture.whenStable();

    expect(svg(fixture.nativeElement as HTMLElement)).toBe(before);
    expect(before.style.height).toBe('12px');
  });

  it('swaps icons', async () => {
    const fixture = await mount();

    fixture.componentInstance.icon.set(XIconComponent);
    await fixture.whenStable();

    const root = fixture.nativeElement as HTMLElement;

    expect(svgs(root)).toHaveLength(1);
    expect(svg(root)).toHaveAttribute('x-icon');
    expectGlyph(svg(root));
  });

  it('clears when unset', async () => {
    const fixture = await mount();

    fixture.componentInstance.icon.set(undefined);
    await fixture.whenStable();

    expect(svgs(fixture.nativeElement as HTMLElement)).toHaveLength(0);
  });

  it('applies and replaces iconClass', async () => {
    const fixture = await mount((host) => host.iconClass.set('a b'));
    const root = fixture.nativeElement as HTMLElement;

    expect(svg(root)).toHaveClass('a', 'b');

    fixture.componentInstance.iconClass.set('c');
    await fixture.whenStable();

    expect(svg(root)).toHaveClass('c', 'octicon', 'octicon-plus');
    expect(svg(root)).not.toHaveClass('a');
    expect(svg(root)).not.toHaveClass('b');
  });

  it('keeps the icon classes when iconClass clears', async () => {
    const fixture = await mount((host) => host.iconClass.set('a'));
    const root = fixture.nativeElement as HTMLElement;

    for (const cleared of [null, '']) {
      fixture.componentInstance.iconClass.set(cleared);
      await fixture.whenStable();

      expect(svg(root)).toHaveClass('octicon', 'octicon-plus');
      expect(svg(root)).not.toHaveClass('a');

      fixture.componentInstance.iconClass.set('a');
      await fixture.whenStable();
    }
  });

  it('applies a new iconClass to an icon swapped in the same tick', async () => {
    const fixture = await mount((host) => host.iconClass.set('a'));
    const root = fixture.nativeElement as HTMLElement;

    fixture.componentInstance.icon.set(XIconComponent);
    fixture.componentInstance.iconClass.set('b');
    await fixture.whenStable();

    expect(svgs(root)).toHaveLength(1);
    expect(svg(root)).toHaveAttribute('x-icon');
    expect(svg(root)).toHaveClass('octicon', 'octicon-x', 'b');
    expect(svg(root)).not.toHaveClass('a');
  });

  it('keeps iconClass across icon swaps', async () => {
    const fixture = await mount((host) => host.iconClass.set('Button-visual'));
    const root = fixture.nativeElement as HTMLElement;

    fixture.componentInstance.icon.set(XIconComponent);
    await fixture.whenStable();

    expect(svg(root)).toHaveAttribute('x-icon');
    expect(svg(root)).toHaveClass('Button-visual');

    fixture.componentInstance.icon.set(undefined);
    await fixture.whenStable();
    fixture.componentInstance.icon.set(PlusIconComponent);
    await fixture.whenStable();

    expect(svg(root)).toHaveAttribute('plus-icon');
    expect(svg(root)).toHaveClass('Button-visual');
  });
});
