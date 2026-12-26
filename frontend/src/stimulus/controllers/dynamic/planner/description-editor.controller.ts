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

import { toEditableBlocks } from '../../../../react/planner/messageMarkdown';
import type { MessageEditor } from '../../../../react/planner/messageSchema';
import MessageEditorController from './message-editor.controller';

/** Edits the description of a to-do, which is optional and submitted with the rest of the form. */
export default class DescriptionEditorController extends MessageEditorController {
  static values = { ...MessageEditorController.values, content: String };

  declare readonly contentValue:string;

  private loaded:string|null = null;

  protected load(editor:MessageEditor):void {
    if (this.contentValue) {
      editor.replaceBlocks(editor.document, toEditableBlocks(editor.tryParseMarkdownToBlocks(this.contentValue)));
    }
    this.loaded = this.markdown;
  }

  /** Untouched, it stays as it was, with everything that the editor may not know. */
  protected get submittedText():string {
    return this.loaded === null || this.markdown === this.loaded ? this.contentValue : this.markdown;
  }

  protected get isSubmittable():boolean {
    return this.uploading === 0;
  }

  protected passOnEscape():void {
    this.element.closest('dialog')?.close();
  }
}
