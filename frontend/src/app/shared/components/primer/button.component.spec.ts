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
import { StarIconComponent, SVGSize, TriangleDownIconComponent } from '@openproject/octicons-angular';
import { TestBed } from '@angular/core/testing';
import { fireEvent, screen } from '@testing-library/dom';
import {
  PrimerButtonComponent,
  PrimerButtonLeadingVisualDirective,
  PrimerButtonScheme,
  PrimerButtonTrailingActionDirective,
} from './button.component';

@Component({
  imports: [
    PrimerButtonComponent,
    PrimerButtonLeadingVisualDirective,
    PrimerButtonTrailingActionDirective,
    StarIconComponent,
    TriangleDownIconComponent,
  ],
  template: `
    <button
      primerButton
      class="consumer-class"
      [scheme]="scheme()"
      (click)="clicks.set(clicks() + 1)"
    >
      @if (leadingIcon()) {
        <svg star-icon leadingVisual [size]="iconSize()"></svg>
      }
      Star it
      @if (trailingAction()) {
        <svg triangle-down-icon trailingAction [size]="iconSize()"></svg>
      }
    </button>
  `,
})
class HostComponent {
  readonly scheme = signal<PrimerButtonScheme>('default');
  readonly leadingIcon = signal(false);
  readonly trailingAction = signal(false);
  readonly iconSize = signal<SVGSize>('small');
  readonly clicks = signal(0);
}

describe('PrimerButtonComponent', () => {
  const mount = async (configure:(host:HostComponent) => void = () => undefined) => {
    const fixture = TestBed.createComponent(HostComponent);
    configure(fixture.componentInstance);
    await fixture.whenStable();
    return fixture;
  };

  it('renders the label inside the host button without a wrapper', async () => {
    const fixture = await mount();
    const button = screen.getByRole('button', { name: 'Star it' });

    expect(button.parentElement).toBe(fixture.nativeElement);
    expect(button).toHaveClass('Button', 'Button--medium', 'Button--secondary', 'consumer-class');
    expect(button).not.toHaveClass('Button--iconOnly');
    expect(button).toHaveAttribute('type', 'button');
    expect(button.querySelector('.Button-content > .Button-label')).toHaveTextContent('Star it');
  });

  it('applies the link scheme', async () => {
    await mount((host) => host.scheme.set('link'));

    expect(screen.getByRole('button')).toHaveClass('Button--link');
    expect(screen.getByRole('button')).not.toHaveClass('Button--secondary');
  });

  it('renders no leading visual without an icon', async () => {
    await mount();

    expect(screen.getByRole('button').querySelector('.Button-leadingVisual')).toBeNull();
  });

  it('renders the leading icon as a decorative visual', async () => {
    await mount((host) => host.leadingIcon.set(true));

    const visual = screen.getByRole('button').querySelector('.Button-leadingVisual svg[star-icon]');

    expect(visual).not.toBeNull();
    expect(visual?.querySelector('path')?.getAttribute('d')).toBeTruthy();
    expect(visual).toHaveAttribute('aria-hidden', 'true');
    expect(screen.getByRole('button')).toHaveAccessibleName('Star it');
  });

  it('renders no trailing action without an icon', async () => {
    await mount();

    expect(screen.getByRole('button').querySelector('.Button-trailingAction')).toBeNull();
  });

  it('renders the trailing action as a decorative visual after the content', async () => {
    await mount((host) => host.trailingAction.set(true));

    const visual = screen.getByRole('button').querySelector(':scope > .Button-content + .Button-trailingAction svg[triangle-down-icon]');

    expect(visual).not.toBeNull();
    expect(visual?.querySelector('path')?.getAttribute('d')).toBeTruthy();
    expect(visual).toHaveAttribute('aria-hidden', 'true');
    expect(screen.getByRole('button')).toHaveAccessibleName('Star it');
  });

  it('adds and removes its visuals when the projected icons toggle', async () => {
    const fixture = await mount();
    const button = screen.getByRole('button');
    const toggle = async (shown:boolean) => {
      fixture.componentInstance.leadingIcon.set(shown);
      fixture.componentInstance.trailingAction.set(shown);
      await fixture.whenStable();
    };

    for (const shown of [true, false, true]) {
      await toggle(shown);

      const leading = button.querySelector(':scope > .Button-content > .Button-leadingVisual svg[star-icon] path');
      const trailing = button.querySelector(':scope > .Button-content + .Button-trailingAction svg[triangle-down-icon] path');

      expect(Boolean(leading?.getAttribute('d'))).toBe(shown);
      expect(Boolean(trailing?.getAttribute('d'))).toBe(shown);
      expect(button.querySelectorAll('.Button-visual')).toHaveLength(shown ? 2 : 0);
    }
  });

  it('renders its icons at the given size', async () => {
    await mount((host) => {
      host.leadingIcon.set(true);
      host.trailingAction.set(true);
      host.iconSize.set('xsmall');
    });

    const icons = screen.getByRole('button').querySelectorAll<SVGElement>('.Button-visual svg');

    expect(icons).toHaveLength(2);
    icons.forEach((icon) => expect(icon.getBoundingClientRect().height).toBe(12));
  });

  it('handles native clicks', async () => {
    const fixture = await mount();

    fireEvent.click(screen.getByRole('button'));

    expect(fixture.componentInstance.clicks()).toBe(1);
  });
});
