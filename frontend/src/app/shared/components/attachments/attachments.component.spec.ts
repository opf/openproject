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

import { CommonModule } from '@angular/common';
import { ChangeDetectionStrategy, Component, Input } from '@angular/core';
import { TestBed } from '@angular/core/testing';
import { onTestFinished } from 'vitest';
import { By } from '@angular/platform-browser';
import { EMPTY, of, Subject } from 'rxjs';
import { defineTestCustomElement, TestCustomElement } from 'core-app/shared/helpers/angular/custom-element.spec-helper';
import { IAttachment } from 'core-app/core/state/attachments/attachment.model';
import { States } from 'core-app/core/states/states.service';
import { I18nService } from 'core-app/core/i18n/i18n.service';
import { HalResource } from 'core-app/features/hal/resources/hal-resource';
import { HalResourceService } from 'core-app/features/hal/services/hal-resource.service';
import { AttachmentsResourceService } from 'core-app/core/state/attachments/attachments.service';
import { ToastService } from 'core-app/shared/components/toaster/toast.service';
import { OpUploadService } from 'core-app/core/upload/upload.service';
import { TimezoneService } from 'core-app/core/datetime/timezone.service';
import { OpAttachmentsComponent } from './attachments.component';

@Component({
  selector: 'op-attachment-list',
  template: '',
  changeDetection: ChangeDetectionStrategy.OnPush,
  host: { '[attr.data-show-delete]': 'showDelete', '[attr.data-show-timestamp]': 'showTimestamp' },
})
class AttachmentListStubComponent {
  @Input() attachments:IAttachment[];
  @Input() collectionKey:string;
  @Input() showTimestamp:boolean;
  @Input() showDelete:boolean;
}

describe('attachment rendering states', () => {
  it('preserves pending, empty and populated collections', () => {
    TestBed.configureTestingModule({
      declarations: [OpAttachmentsComponent],
      imports: [CommonModule, AttachmentListStubComponent],
      providers: [
        { provide: I18nService, useValue: { t: (key:string) => key } },
        ...[States, HalResourceService, AttachmentsResourceService, ToastService, OpUploadService, TimezoneService]
          .map((provide) => ({ provide, useValue: {} })),
      ],
    });
    const ngOnInit = vi.spyOn(OpAttachmentsComponent.prototype, 'ngOnInit').mockImplementation(() => undefined);
    const collectionKey = vi.spyOn(OpAttachmentsComponent.prototype, 'collectionKey', 'get').mockReturnValue('new');
    const fixture = TestBed.createComponent(OpAttachmentsComponent);
    const resource = Object.create(HalResource.prototype) as HalResource;
    Object.defineProperty(resource, 'canAddAttachments', { value: true });
    fixture.componentRef.setInput('resource', resource);
    const attachments = new Subject<IAttachment[]>();
    fixture.componentInstance.attachments$ = attachments;
    const host = fixture.nativeElement as HTMLElement;

    fixture.detectChanges();
    expect(host.querySelector('op-attachment-list')).toBeNull();
    expect(host.textContent).toContain('js.label_drop_files');

    attachments.next([]);
    fixture.detectChanges();
    expect(host.querySelector('op-attachment-list')).toBeNull();
    expect(host.textContent).toContain('js.label_drop_or_click_files');

    const populated = [{} as IAttachment];
    attachments.next(populated);
    fixture.detectChanges();
    const list = fixture.debugElement.query(By.directive(AttachmentListStubComponent)).componentInstance as AttachmentListStubComponent;
    expect(list.attachments).toBe(populated);
    expect(host.textContent).toContain('js.label_drop_files');
    fixture.destroy();
    expect(attachments.observed).toBe(false);
    ngOnInit.mockRestore();
    collectionKey.mockRestore();
  });
});

describe('OpAttachmentsComponent as a custom element', () => {
  const createHalResource = vi.fn((json:Record<string, unknown>) => Object.defineProperties(
    Object.create(HalResource.prototype) as HalResource,
    Object.fromEntries(Object.entries(json).map(([key, value]) => [key, { value, writable: true }])),
  ));
  const attachFiles = vi.fn(() => EMPTY);
  const forResource = vi.fn(() => ({ changes$: () => EMPTY }));
  const resource = { id: '5', canAddAttachments: true, attachments: { href: '/api/v3/things/5/attachments' } };
  let custom:TestCustomElement;

  async function define(attributes:Record<string, string|null> = {}) {
    custom = await defineTestCustomElement(OpAttachmentsComponent, { resource: JSON.stringify(resource), ...attributes });
  }

  const dropBox = () => custom.element.querySelector('[data-test-selector="op-attachments--drop-box"]');
  const list = () => custom.element.querySelector<HTMLElement>('op-attachment-list')!.dataset;
  const uploadButton = () => custom.element.querySelector('[data-test-selector="op-attachments--upload-button"]');

  beforeEach(() => {
    createHalResource.mockClear();
    TestBed.configureTestingModule({
      declarations: [OpAttachmentsComponent],
      imports: [CommonModule, AttachmentListStubComponent],
      providers: [
        { provide: I18nService, useValue: { t: (key:string) => key } },
        { provide: States, useValue: { forResource } },
        { provide: HalResourceService, useValue: { createHalResource } },
        {
          provide: AttachmentsResourceService,
          useValue: { requireCollection: () => of([]), collection: () => of([{}]), attachFiles },
        },
        ...[ToastService, OpUploadService, TimezoneService].map((provide) => ({ provide, useValue: {} })),
      ],
    });
  });

  it('turns the resource attribute into a HalResource', async () => {
    await define();

    expect(createHalResource).toHaveBeenCalledWith(resource, true);
    expect(forResource).toHaveBeenCalledWith(expect.any(HalResource));
    expect(dropBox()).not.toBeNull();
  });

  it('hides uploading with allow-uploading="false"', async () => {
    await define({ 'allow-uploading': 'false' });

    expect(dropBox()).toBeNull();
  });

  it('shows the upload button unless an external upload button is given', async () => {
    await define();
    expect(uploadButton()).not.toBeNull();

    const button = document.createElement('button');
    button.id = 'external-upload';
    document.body.append(button);
    onTestFinished(() => button.remove());
    await define({ 'external-upload-button': '#external-upload' });
    expect(uploadButton()).toBeNull();
  });

  it('passes removal and timestamp options to the list', async () => {
    await define();
    expect(list()).toMatchObject({ showDelete: 'true', showTimestamp: 'true' });

    await define({ 'allow-removal': 'false', 'show-timestamp': 'false' });
    expect(list()).toMatchObject({ showDelete: 'false', showTimestamp: 'false' });
  });
});
