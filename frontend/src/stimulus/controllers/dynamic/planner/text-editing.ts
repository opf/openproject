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

import type { ICKEditorInstance } from 'core-app/shared/components/editor/components/ckeditor/ckeditor.types';
import { TextAnchor, TextIndex } from './text-anchor';

type ModelRange = ReturnType<ICKEditorInstance['model']['createRangeIn']>;

const MARKER = 'planner-discussion';
/** What is sent once the text is saved. */
export interface Unsaved {
  body:FormData;
  url:string;
}

export const DRAFT = 'draft';

/**
 * The passages of a text while it is edited. The editor moves its markers along with the text, and leaves
 * them out of the saved text and the undo history.
 */
export class TextEditing {
  /** The text as it was displayed before editing it. */
  readonly before:TextIndex|null;
  readonly unsaved = new Map<string, Unsaved>();
  cancelled = false;

  private readonly anchors = new Map<string, TextAnchor>();
  private readonly pins = new Map<string, HTMLElement>();
  private unsavedCount = 0;

  constructor(
    readonly editor:ICKEditorInstance,
    readonly element:HTMLElement,
    displayed:HTMLElement|undefined,
    private readonly contextLength:number,
    onChange:() => void,
  ) {
    this.before = displayed ? new TextIndex(displayed) : null;
    const { pins } = this;

    editor.conversion.for('editingDowncast').markerToElement({
      model: MARKER,
      view: ({ markerName, isOpening }, { writer }) => {
        const pin = isOpening ? undefined : pins.get(markerName.split(':')[1]);

        return writer.createUIElement('span', { class: 'planner-discussion-pin' }, function render(document) {
          const element = this.toDomElement(document);
          if (pin) { element.append(pin); }

          return element;
        });
      },
    });
    editor.model.document.on('change:data', onChange);
  }

  get ids():string[] {
    return Array.from(this.pins.keys());
  }

  anchorOf(id:string):TextAnchor|undefined {
    return this.anchors.get(id);
  }

  pinOf(id:string):HTMLElement|undefined {
    return this.pins.get(id);
  }

  /** Keeps the passage marked. One that was deleted is looked for again, as undoing may bring it back. */
  mark(id:string, anchor:TextAnchor, buildPin:() => HTMLElement):Range|null {
    if (!this.pins.has(id)) { this.pins.set(id, buildPin()); }

    if (!this.modelRange(id)) {
      const found = new TextIndex(this.element).find(this.anchors.get(id) ?? anchor);
      const range = found && this.toModel(found);
      if (range) { this.place(id, range); }
    }

    return this.follow(id);
  }

  markSelection(id:string, pin:HTMLElement):Range|null {
    const range = this.editor.model.document.selection.getFirstRange();
    if (!range) { return null; }

    this.pins.set(id, pin);
    this.place(id, range);

    return this.follow(id);
  }

  /** Turns the draft into a discussion or to-do that is created together with the text it belongs to. */
  keepUntilSaved(unsaved:Unsaved, pin:HTMLElement):void {
    const range = this.modelRange(DRAFT);
    if (!range) { return; }

    this.unsavedCount += 1;
    const id = `unsaved-${this.unsavedCount}`;
    this.unsaved.set(id, unsaved);
    this.pins.set(id, pin);
    this.place(id, range);
    this.follow(id);
  }

  remove(id:string):void {
    this.pins.delete(id);
    this.anchors.delete(id);
    this.unsaved.delete(id);

    const name = this.nameOf(id);
    if (this.editor.state !== 'destroyed' && this.editor.model.markers.has(name)) {
      this.editor.model.change((writer) => writer.removeMarker(name));
    }
  }

  private follow(id:string):Range|null {
    const modelRange = this.modelRange(id);
    if (!modelRange) { return null; }

    const { mapper, view } = this.editor.editing;
    const range = view.domConverter.viewRangeToDom(mapper.toViewRange(modelRange));
    const anchor = new TextIndex(this.element).anchorFor(range, this.contextLength);
    if (anchor) { this.anchors.set(id, anchor); }

    return range;
  }

  private place(id:string, range:ModelRange):void {
    const name = this.nameOf(id);

    this.editor.model.change((writer) => {
      if (this.editor.model.markers.has(name)) { writer.removeMarker(name); }
      writer.addMarker(name, { range, usingOperation: false, affectsData: false });
    });
  }

  private modelRange(id:string):ModelRange|null {
    const range = this.editor.model.markers.get(this.nameOf(id))?.getRange();

    return range && !range.isCollapsed && range.root.rootName !== '$graveyard' ? range : null;
  }

  private toModel(range:Range):ModelRange|null {
    const { mapper, view } = this.editor.editing;
    const viewRange = view.domConverter.domRangeToView(range);

    return viewRange && mapper.toModelRange(viewRange);
  }

  private nameOf(id:string):string {
    return `${MARKER}:${id}`;
  }
}
