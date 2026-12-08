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
import { fireEvent, within } from '@testing-library/dom';
import { I18nService } from 'core-app/core/i18n/i18n.service';
import { OpModalService } from 'core-app/shared/components/modal/modal.service';
import { OpTooltipDirective } from 'core-app/shared/components/primer/tooltip.directive';
import { QuestionIconComponent } from '@openproject/octicons-angular';
import { StaticAttributeHelpTextComponent } from './static-attribute-help-text.component';
import { StaticAttributeHelpTextModalComponent } from './static-attribute-help-text.modal';

describe('StaticAttributeHelpTextComponent', () => {
  let fixture:ComponentFixture<StaticAttributeHelpTextComponent>;
  let host:HTMLElement;
  let modalServiceStub:{ show:ReturnType<typeof vi.fn> };

  const button = () => within(host).getByRole('button', { name: 'Show help text' });

  beforeEach(async () => {
    modalServiceStub = { show: vi.fn() };

    await TestBed
      .configureTestingModule({
        declarations: [StaticAttributeHelpTextComponent],
        providers: [
          { provide: OpModalService, useValue: modalServiceStub },
          { provide: I18nService, useValue: { t: () => 'Show help text' } },
        ],
        imports: [QuestionIconComponent, OpTooltipDirective],
      })
      .compileComponents();

    fixture = TestBed.createComponent(StaticAttributeHelpTextComponent);
    fixture.componentRef.setInput('title', 'Project folder');
    fixture.componentRef.setInput('content', 'Some help');
    host = fixture.nativeElement as HTMLElement;
    fixture.detectChanges();
  });

  it('renders a native button', () => {
    expect(button()).toHaveAttribute('type', 'button');
  });

  it('names the button by a label tooltip to its south west', () => {
    const tooltip = within(host).getByText('Show help text', { selector: 'tool-tip' });

    expect(button()).toHaveAccessibleName('Show help text');
    expect(tooltip).toHaveAttribute('data-type', 'label');
    expect(tooltip).toHaveAttribute('data-direction', 'sw');
  });

  it('opens the help text modal on click', () => {
    fireEvent.click(button());

    expect(modalServiceStub.show).toHaveBeenCalledExactlyOnceWith(
      StaticAttributeHelpTextModalComponent,
      expect.anything(),
      { title: 'Project folder', content: 'Some help' },
    );
  });
});
