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

import { Controller } from '@hotwired/stimulus';
import { FetchResponse, post } from '@rails/request.js';

import { showErrorToast } from 'core-stimulus/helpers/toast-helpers';

export default class IfcModelDirectUploadController extends Controller {
  static targets = ['form', 'fileInput', 'defaultCheckbox', 'submitButton'];

  static values = {
    attachmentId: Number,
    validateFileUrl: String,
    setAttributesUrl: String,
  };

  declare readonly formTarget:HTMLFormElement;
  declare readonly fileInputTarget:HTMLInputElement;
  declare readonly defaultCheckboxTarget:HTMLInputElement;
  declare readonly submitButtonTarget:HTMLButtonElement;

  declare attachmentIdValue:number;
  declare validateFileUrlValue:string;
  declare setAttributesUrlValue:string;

  connect():void {
    this.submitButtonTarget.disabled = false;
  }

  validateFile():void {
    this.fileInputTarget.setCustomValidity('');

    const file = this.selectedFile();
    if (!file) {
      return;
    }

    void post(this.validateFileUrlValue, { body: { fileSize: String(file.size) }, responseKind: 'json' })
      .then(async (response) => {
        if (response.unprocessableEntity && this.selectedFile() === file) {
          await this.reportFileError(response);
        }
      });
  }

  storeAttributesAndUpload(event:SubmitEvent):void {
    event.preventDefault();

    const file = this.selectedFile();
    if (this.submitButtonTarget.disabled || !file) {
      return;
    }

    this.submitButtonTarget.disabled = true;

    void post(this.setAttributesUrlValue, {
      body: {
        attachment_id: String(this.attachmentIdValue),
        title: this.trimFileExtension(file.name),
        isDefault: String(this.defaultCheckboxTarget.checked),
        fileSize: String(file.size),
      },
      responseKind: 'json',
    })
      .then(async (response) => {
        if (response.ok) {
          // Native submit, so the upload is not intercepted by this handler again.
          this.formTarget.submit();
          return;
        }

        this.submitButtonTarget.disabled = false;

        if (response.unprocessableEntity) {
          await this.reportFileError(response);
        } else {
          showErrorToast();
        }
      })
      .catch(() => {
        this.submitButtonTarget.disabled = false;
        showErrorToast();
      });
  }

  private selectedFile():File|undefined {
    return this.fileInputTarget.files?.[0];
  }

  private async reportFileError(response:FetchResponse):Promise<void> {
    const { error } = await response.json as { error:string };

    this.fileInputTarget.setCustomValidity(error);
    this.fileInputTarget.reportValidity();
  }

  private trimFileExtension(fileName:string):string {
    const fileNameParts = fileName.split('.');
    return fileNameParts.slice(0, -1).join('.');
  }
}
