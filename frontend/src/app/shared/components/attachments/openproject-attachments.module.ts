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

import { NgModule } from '@angular/core';
import { CommonModule } from '@angular/common';
import { ReactiveFormsModule } from '@angular/forms';
import { PencilIconComponent } from '@openproject/octicons-angular';

import { IconModule } from 'core-app/shared/components/icon/icon.module';
import { OpSpotModule } from 'core-app/spot/spot.module';

import { OpAttachmentsComponent } from './attachments.component';
import { OpAttachmentListComponent } from './attachment-list/attachment-list.component';
import { OpAttachmentListItemComponent } from './attachment-list/attachment-list-item.component';
import { OpTooltipDirective } from 'core-app/shared/components/primer/tooltip.directive';
import { FocusModule } from 'core-app/shared/directives/focus/focus.module';
import { OpAttachmentEditModalComponent } from './attachment-list/attachment-edit.modal';

@NgModule({
  imports: [
    CommonModule,
    ReactiveFormsModule,
    IconModule,
    OpSpotModule,
    OpTooltipDirective,
    FocusModule,
    PencilIconComponent,
  ],
  declarations: [
    OpAttachmentsComponent,
    OpAttachmentListComponent,
    OpAttachmentListItemComponent,
    OpAttachmentEditModalComponent,
  ],
  exports: [
    OpAttachmentListComponent,
    OpAttachmentsComponent,

    OpAttachmentListItemComponent,
  ],
})
export class OpenprojectAttachmentsModule {
}
