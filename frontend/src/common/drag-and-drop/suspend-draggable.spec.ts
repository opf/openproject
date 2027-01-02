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

import { fireEvent, within } from '@testing-library/dom';
import { suspendDraggable } from './suspend-draggable';

describe('suspendDraggable', () => {
  let item:HTMLElement;
  let input:HTMLElement;
  let textarea:HTMLElement;
  let checkbox:HTMLElement;
  let button:HTMLElement;
  let label:HTMLElement;

  beforeEach(() => {
    item = document.createElement('div');
    item.setAttribute('draggable', 'true');
    item.innerHTML = `
      <input type="text" aria-label="Subject">
      <textarea aria-label="Description"></textarea>
      <input type="checkbox" aria-label="Done">
      <button type="button">Open</button>
      <span>Label</span>
    `;
    document.body.appendChild(item);

    const fields = within(item);
    input = fields.getByRole('textbox', { name: 'Subject' });
    textarea = fields.getByRole('textbox', { name: 'Description' });
    checkbox = fields.getByRole('checkbox', { name: 'Done' });
    button = fields.getByRole('button', { name: 'Open' });
    label = fields.getByText('Label');
  });

  afterEach(() => {
    document.body.replaceChildren();
  });

  it('suspends on pointerdown in a text field', () => {
    suspendDraggable(item);

    fireEvent.pointerDown(input);
    expect(item).toHaveAttribute('draggable', 'false');

    fireEvent.pointerDown(textarea);
    expect(item).toHaveAttribute('draggable', 'false');
  });

  it('keeps dragging on for a pointerdown on a non-text control or plain content', () => {
    suspendDraggable(item);

    fireEvent.pointerDown(checkbox);
    expect(item).toHaveAttribute('draggable', 'true');

    fireEvent.pointerDown(button);
    expect(item).toHaveAttribute('draggable', 'true');

    fireEvent.pointerDown(label);
    expect(item).toHaveAttribute('draggable', 'true');
  });

  it('restores dragging on the next pointerdown outside a text field', () => {
    suspendDraggable(item);

    fireEvent.pointerDown(input);
    fireEvent.pointerDown(label);

    expect(item).toHaveAttribute('draggable', 'true');
  });

  it('suspends on pointerdown where canDragFrom refuses a drag', () => {
    suspendDraggable(item, (target) => target === button);

    fireEvent.pointerDown(label);
    expect(item).toHaveAttribute('draggable', 'false');

    fireEvent.pointerDown(button);
    expect(item).toHaveAttribute('draggable', 'true');
  });

  it('suspends on pointerdown in a text field even where canDragFrom allows a drag', () => {
    suspendDraggable(item, () => true);

    fireEvent.pointerDown(input);

    expect(item).toHaveAttribute('draggable', 'false');
  });

  it('keeps the decision of the press when the press moves focus out of a control', () => {
    suspendDraggable(item, (target) => target === button);

    fireEvent.focusIn(checkbox);
    fireEvent.pointerDown(label);
    fireEvent.focusOut(checkbox, { relatedTarget: null });

    expect(item).toHaveAttribute('draggable', 'false');
  });

  it('cleanup stops reacting and leaves the attribute alone', () => {
    const cleanup = suspendDraggable(item);

    fireEvent.pointerDown(input);
    cleanup();
    expect(item).toHaveAttribute('draggable', 'false');

    fireEvent.pointerDown(label);
    expect(item).toHaveAttribute('draggable', 'false');
  });
});
