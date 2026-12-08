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

import { Component } from '@angular/core';
import { ComponentFixture, TestBed } from '@angular/core/testing';
import { screen } from '@testing-library/dom';
import { fileDirectoryFillIconData, graphIconData, noteIconData } from '@openproject/octicons-angular';
import { server, userEvent } from 'vitest/browser';
import { I18nService } from 'core-app/core/i18n/i18n.service';
import { DynamicIconName } from 'core-app/shared/components/primer/dynamic-icon-map';
import { BlankslateHeadingLevel } from './blankslate.component';
import { NoResultsActionDirective, NoResultsComponent } from './no-results.component';

@Component({
  template: '<op-no-results><button opNoResultsAction type="button">Create item</button></op-no-results>',
  imports: [NoResultsComponent, NoResultsActionDirective],
})
class WithActionComponent {}

@Component({
  template: `
    <h3>Items</h3>
    <button type="button">Filter items</button>
    <op-no-results [headingLevel]="4" title="No items" message="Create an item to get started.">
      <a opNoResultsAction href="/items/new">Create item</a>
    </op-no-results>
  `,
  imports: [NoResultsComponent, NoResultsActionDirective],
})
class WithNavigationActionComponent {}

describe('NoResultsComponent', () => {
  const I18nStub = {
    t(key:string) {
      return { 'js.label_no_data': 'No data to display' }[key] ?? key;
    },
  };

  let fixture:ComponentFixture<NoResultsComponent>;

  beforeEach(async () => {
    await TestBed.configureTestingModule({
      imports: [NoResultsComponent],
      providers: [{ provide: I18nService, useValue: I18nStub }],
    }).compileComponents();

    fixture = TestBed.createComponent(NoResultsComponent);
    document.body.appendChild(fixture.nativeElement as HTMLElement);
  });

  afterEach(() => {
    fixture.destroy();
  });

  function render(inputs:{ icon?:DynamicIconName, image?:string, imageSize?:number, title?:string, message?:string, headingLevel?:BlankslateHeadingLevel, spacious?:boolean } = {}):void {
    Object.entries(inputs).forEach(([key, value]) => fixture.componentRef.setInput(key, value));
    fixture.detectChanges();
  }

  const icon = () => (fixture.nativeElement as HTMLElement).querySelector<SVGElement>('svg.blankslate-icon');

  it('renders a Primer Blankslate with the generic no data label as a level 3 heading', () => {
    render();

    expect(fixture.nativeElement.querySelector('.blankslate-container > .blankslate')).toBeInTheDocument();
    expect(screen.getByRole('heading', { level: 3, name: 'No data to display' })).toHaveClass('blankslate-heading');
  });

  it('renders a default Blankslate', () => {
    render();

    expect(fixture.nativeElement.querySelector('.blankslate')).not.toHaveClass('blankslate-spacious');
  });

  it('renders a spacious Blankslate', () => {
    render({ spacious: true });

    expect(fixture.nativeElement.querySelector('.blankslate')).toHaveClass('blankslate-spacious');
  });

  it('renders the heading at the given level', () => {
    render({ headingLevel: 4 });

    expect(screen.getByRole('heading', { level: 4, name: 'No data to display' })).toHaveClass('blankslate-heading');
  });

  it('renders the given title as the heading', () => {
    render({ title: 'No work packages to display.' });

    expect(screen.getByRole('heading', { name: 'No work packages to display.' })).toBeInTheDocument();
    expect(screen.queryByText('No data to display')).not.toBeInTheDocument();
  });

  it('omits the description without a message', () => {
    render();

    expect(fixture.nativeElement.querySelector('p')).not.toBeInTheDocument();
  });

  it('renders the message as a plain text description', () => {
    render({ message: 'Either none have been created or all are <b>filtered</b> out.' });

    const description = screen.getByText('Either none have been created or all are <b>filtered</b> out.');
    expect(description).toHaveClass('blankslate-description');
    expect(fixture.nativeElement.querySelector('blankslate-description > p')).toBe(description);
    expect(screen.getByRole('heading').parentElement?.nextElementSibling).toContainElement(description);
    expect(description.querySelector('b')).not.toBeInTheDocument();
  });

  it('hides the action slot without an action', () => {
    render();

    expect(fixture.nativeElement.querySelector('.blankslate-action')).not.toBeVisible();
  });

  it('renders a projected action below the description', () => {
    const host = TestBed.createComponent(WithActionComponent);
    document.body.appendChild(host.nativeElement as HTMLElement);
    host.detectChanges();

    const action = host.nativeElement.querySelector('.blankslate .blankslate-action');
    expect(action).toBeVisible();
    expect(action).toContainElement(screen.getByRole('button', { name: 'Create item' }));
    host.destroy();
  });

  it('omits the icon without one', () => {
    render();

    expect(icon()).not.toBeInTheDocument();
  });

  it('renders a decorative image in place of the icon', () => {
    const image = 'data:image/gif;base64,R0lGODlhAQABAIAAAAAAAP///yH5BAEAAAAALAAAAAABAAEAAAIBRAA7';
    render({ image, icon: 'note' });

    const visual = (fixture.nativeElement as HTMLElement).querySelector('img');
    expect(visual).toHaveClass('blankslate-image');
    expect(visual).toHaveAttribute('src', image);
    expect(visual).toHaveAttribute('alt', '');
    expect(visual).toHaveStyle({ width: '56px', height: '56px' });
    expect(icon()).not.toBeInTheDocument();
    expect(screen.queryByRole('img')).not.toBeInTheDocument();
  });

  it('overrides the default image size via imageSize', () => {
    const image = 'data:image/gif;base64,R0lGODlhAQABAIAAAAAAAP///yH5BAEAAAAALAAAAAABAAEAAAIBRAA7';
    render({ image, imageSize: 130 });

    const visual = (fixture.nativeElement as HTMLElement).querySelector('img');
    expect(visual).toHaveStyle({ width: '130px', height: '130px' });
  });

  it('keeps navigation actions after the message and reachable with Tab', async () => {
    const host = TestBed.createComponent(WithNavigationActionComponent);
    document.body.appendChild(host.nativeElement as HTMLElement);
    host.detectChanges();

    const heading = screen.getByRole('heading', { level: 4, name: 'No items' });
    const description = screen.getByText('Create an item to get started.');
    const link = screen.getByRole('link', { name: 'Create item' });

    expect(heading.parentElement?.nextElementSibling).toContainElement(description);
    expect(description.parentElement?.nextElementSibling).toContainElement(link);
    expect(link).toHaveAttribute('href', '/items/new');

    screen.getByRole('button', { name: 'Filter items' }).focus();
    if (server.browser === 'webkit') {
      await userEvent.keyboard('{Alt>}{Tab}{/Alt}');
    } else {
      await userEvent.tab();
    }

    expect(link).toHaveFocus();
  });

  it.each([
    { name: 'file-directory-fill', data: fileDirectoryFillIconData },
    { name: 'note', data: noteIconData },
    { name: 'graph', data: graphIconData },
  ] as const)('renders the $name icon as decorative', ({ name, data }) => {
    render({ icon: name });

    expect(icon()).toHaveClass('octicon', 'blankslate-icon');
    expect(icon()).toHaveAttribute('aria-hidden', 'true');
    expect(icon()?.querySelector('path')).toHaveAttribute('d', data['24'].paths[0]);
  });
});
