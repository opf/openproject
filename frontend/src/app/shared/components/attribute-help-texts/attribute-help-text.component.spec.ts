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

import { ComponentFixture, TestBed } from '@angular/core/testing';
import { fireEvent, waitFor, within } from '@testing-library/dom';
import { userEvent } from 'vitest/browser';
import { AttributeHelpTextComponent } from 'core-app/shared/components/attribute-help-texts/attribute-help-text.component';
import { I18nService } from 'core-app/core/i18n/i18n.service';
import { PathHelperService } from 'core-app/core/path-helper/path-helper.service';
import { OpTooltipDirective } from 'core-app/shared/components/primer/tooltip.directive';
import { AttributeHelpTextsService } from './attribute-help-text.service';
import { AttributeHelpTextModalService } from './attribute-help-text-modal.service';
import { QuestionIconComponent } from '@openproject/octicons-angular';

describe('AttributeHelpTextComponent', () => {
  let fixture:ComponentFixture<AttributeHelpTextComponent>;
  let host:HTMLElement;

  const serviceStub = {};
  let modalServiceStub:{ show:ReturnType<typeof vi.fn> };
  const i18nStub = { t: (_scope:string | string[], _options?:Record<string, any>) => 'Show help text' };
  const pathHelperStub = {
    attributeHelpTextsShowDialogPath: (id:string|number) => `/attribute_help_texts/${id}/show_dialog`,
  };

  const link = () => within(host).getByRole('link', { name: 'Show help text' });
  const loaded = () => waitFor(() => expect(link()).toHaveAttribute('aria-disabled', 'false'));

  const clickPreventedByComponent = ():boolean => {
    let prevented = false;
    host.addEventListener('click', (event) => {
      prevented = event.defaultPrevented;
      event.preventDefault();
    }, { once: true });
    fireEvent.click(link());
    return prevented;
  };

  beforeEach(async () => {
    modalServiceStub = {
      show: vi.fn().mockName('AttributeHelpTextModalService.show'),
    };
    modalServiceStub.show.mockResolvedValue(undefined);

    await TestBed
      .configureTestingModule({
        declarations: [
          AttributeHelpTextComponent,
        ],
        providers: [
          { provide: AttributeHelpTextsService, useValue: serviceStub },
          { provide: AttributeHelpTextModalService, useValue: modalServiceStub },
          { provide: I18nService, useValue: i18nStub },
          { provide: PathHelperService, useValue: pathHelperStub },
        ],
        imports: [
          QuestionIconComponent,
          OpTooltipDirective,
        ],
      })
      .compileComponents();

    fixture = TestBed.createComponent(AttributeHelpTextComponent);
    fixture.componentRef.setInput('helpTextId', 1);
    fixture.componentRef.setInput('attribute', 'subject');
    fixture.componentRef.setInput('attributeScope', 'Project');
    host = fixture.nativeElement as HTMLElement;

    fixture.detectChanges();
  });

  it('renders a Primer link to the help text dialog', () => {
    expect(link()).toHaveClass('Link', 'help-text--entry');
    expect(link()).toHaveAttribute('href', '/attribute_help_texts/1/show_dialog');
    expect(link()).toHaveAttribute('data-qa-help-text-for', 'subject');
  });

  it('names the link by a label tooltip to its south west', () => {
    const tooltip = within(host).getByText('Show help text', { selector: 'tool-tip' });

    expect(link()).toHaveAccessibleName('Show help text');
    expect(tooltip).toHaveAttribute('data-type', 'label');
    expect(tooltip).toHaveAttribute('data-direction', 'sw');
  });

  it('renders an extra small question icon', () => {
    expect(link().querySelector('svg')).toHaveAttribute('size', 'xsmall');
  });

  it('opens the dialog on click instead of following the link and is disabled while loading', async () => {
    const prevented = clickPreventedByComponent();
    fixture.detectChanges();

    expect(prevented).toBe(true);
    expect(link()).toHaveAttribute('aria-disabled', 'true');

    await loaded();

    expect(modalServiceStub.show).toHaveBeenCalledExactlyOnceWith('1');
  });

  it('opens the dialog once on Enter, through the native click of the link', async () => {
    link().focus();

    await userEvent.keyboard('{Enter}');
    await loaded();

    expect(modalServiceStub.show).toHaveBeenCalledExactlyOnceWith('1');
  });

  it('leaves Enter itself to the link', () => {
    const notPrevented = fireEvent.keyDown(link(), { key: 'Enter' });

    expect(notPrevented).toBe(true);
    expect(modalServiceStub.show).not.toHaveBeenCalled();
  });

  it('ignores repeated clicks while loading without following the link', async () => {
    fireEvent.click(link());
    fixture.detectChanges();
    const prevented = clickPreventedByComponent();

    await loaded();

    expect(prevented).toBe(true);
    expect(modalServiceStub.show).toHaveBeenCalledExactlyOnceWith('1');
  });
});
