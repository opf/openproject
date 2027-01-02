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

import { ChangeDetectionStrategy, Component, inject } from '@angular/core';
import { UntypedFormControl, UntypedFormGroup, Validators } from '@angular/forms';
import { I18nService } from 'core-app/core/i18n/i18n.service';
import { OpModalComponent } from 'core-app/shared/components/modal/modal.component';
import { IAttachment } from 'core-app/core/state/attachments/attachment.model';
import { AttachmentsResourceService } from 'core-app/core/state/attachments/attachments.service';

interface AttachmentEditFormValue {
  name:string;
  description:string;
}

export function splitFileExtension(fileName:string):[string, string] {
  const dot = fileName.lastIndexOf('.');

  if (dot <= 0) {
    return [fileName, ''];
  }

  return [fileName.slice(0, dot), fileName.slice(dot)];
}

@Component({
  templateUrl: './attachment-edit.modal.html',
  changeDetection: ChangeDetectionStrategy.OnPush,
  standalone: false,
})
export class OpAttachmentEditModalComponent extends OpModalComponent {
  private readonly I18n = inject(I18nService);

  private readonly attachmentsResourceService = inject(AttachmentsResourceService);

  private readonly attachment = this.locals.attachment as IAttachment;

  public readonly baseName:string;

  public readonly extension:string;

  public isBusy = false;

  public text = {
    title: this.I18n.t('js.attachments.edit.title'),
    name: this.I18n.t('js.attachments.edit.name'),
    description: this.I18n.t('js.attachments.edit.description'),
    descriptionPlaceholder: this.I18n.t('js.attachments.edit.description_placeholder'),
    buttonSave: this.I18n.t('js.button_save'),
    buttonCancel: this.I18n.t('js.button_cancel'),
  };

  public form:UntypedFormGroup;

  constructor() {
    super();

    [this.baseName, this.extension] = splitFileExtension(this.attachment.fileName);

    this.form = new UntypedFormGroup({
      // eslint-disable-next-line @typescript-eslint/unbound-method
      name: new UntypedFormControl(this.baseName, [Validators.required]),
      description: new UntypedFormControl(this.attachment.description?.raw || ''),
    });
  }

  public save(event?:Event):void {
    event?.preventDefault();

    if (this.isBusy || this.form.invalid) {
      return;
    }

    const { name, description } = this.form.value as AttachmentEditFormValue;

    this.isBusy = true;
    this.attachmentsResourceService
      .updateAttachment(this.attachment, {
        fileName: `${name.trim()}${this.extension}`,
        description: { raw: description.trim() },
      })
      .subscribe({
        next: () => this.closeMe(),
        error: () => {
          this.isBusy = false;
          this.cdRef.markForCheck();
        },
      });
  }
}
