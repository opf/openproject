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

import { setupStimulusTest, type StimulusTestContext } from 'core-stimulus/test-helpers';
import type FiltersFormControllerType from './filters-form.controller';

describe('Filters form focus', () => {
  const target = 'data-filter-name="test" data-filter--filters-form-target="filterValueContainer"';

  let ctx:StimulusTestContext;
  let Controller:typeof FiltersFormControllerType;

  beforeAll(async () => {
    ({ default: Controller } = await import('./filters-form.controller'));
  });

  afterEach(() => {
    vi.useRealTimers();
    ctx.dispose();
  });

  async function mount(valueMarkup:string, { noValue = false, rowHidden = false } = {}) {
    ctx = await setupStimulusTest({ controllers: { 'filter--filters-form': Controller } });
    await ctx.mount(`<div data-controller="filter--filters-form">
      <button id="previous">Previous</button>
      <select id="add-filter" data-filter--filters-form-target="addFilterSelect">
        <option value=""></option>
        <option value="test">Test</option>
      </select>
      <div data-filter-name="test" data-filter--filters-form-target="filter" ${rowHidden ? 'hidden' : ''}>
        <select id="operator" data-filter-name="test" data-filter--filters-form-target="operator">
          <option value="=" ${noValue ? 'data-no-value' : ''}>is</option>
        </select>
        ${valueMarkup}
      </div>
    </div>`);
    const controller = ctx.getController<FiltersFormControllerType>('filter--filters-form');
    const row = ctx.container.querySelector<HTMLElement>('[data-filter--filters-form-target="filter"]')!;
    ctx.container.querySelector<HTMLButtonElement>('#previous')!.focus();
    vi.useFakeTimers();
    return { controller, row };
  }

  it.each([
    ['text input', `<input id="expected" ${target}>`],
    ['number input', `<input id="expected" type="number" ${target}>`],
    ['autocomplete', `<div ${target}><input type="hidden"><ng-select><input id="expected"></ng-select><input></div>`],
    ['first usable control', `<div ${target}><input disabled><input hidden><input style="display:none"><select id="expected"><option>A</option></select></div>`],
    ['selected segmented button', `<div ${target}><input type="hidden"><button>No</button><button id="expected" aria-current="true">Yes</button></div>`],
    ['first segmented button', `<div ${target}><button id="expected">No</button><button>Yes</button></div>`],
    ['control after a disabled fieldset', `<div ${target}><fieldset disabled><input></fieldset><input id="expected"></div>`],
    ['control after an inert ancestor', `<div ${target}><div inert><input></div><input id="expected"></div>`],
    ['control after visibility:hidden', `<div ${target}><input style="visibility:hidden"><input id="expected"></div>`],
    ['active date branch', `<div ${target}><primer-multi-input><div hidden><input class="days" hidden></div><div><input id="expected" class="singleDay"></div></primer-multi-input></div>`],
  ])('focuses exactly one visible value control: %s', async (_name, markup) => {
    const { controller, row } = await mount(markup);
    const focusEvents:EventTarget[] = [];
    row.addEventListener('focusin', (event) => focusEvents.push(event.target!));

    controller.focusFilterValueIfPossible(row);
    await vi.advanceTimersByTimeAsync(300);

    const expected = ctx.container.querySelector('#expected');
    expect(document.activeElement).toBe(expected);
    expect(focusEvents).toEqual([expected]);
  });

  it('focuses the operator when it needs no value', async () => {
    const { controller, row } = await mount(`<input ${target}>`, { noValue: true });

    controller.focusFilterValueIfPossible(row);
    await vi.advanceTimersByTimeAsync(300);

    expect(document.activeElement).toBe(ctx.container.querySelector('#operator'));
  });

  it('focuses the value control of a filter added through the add-filter select', async () => {
    const { controller, row } = await mount(`<input id="expected" ${target}>`, { rowHidden: true });
    const addFilter = ctx.container.querySelector<HTMLSelectElement>('#add-filter')!;
    addFilter.value = 'test';

    void controller.addFilterByName('test');
    await vi.advanceTimersByTimeAsync(300);

    expect(row.hidden).toBe(false);
    expect(addFilter.selectedIndex).toBe(0);
    expect(addFilter.options[1].disabled).toBe(true);
    expect(document.activeElement).toBe(ctx.container.querySelector('#expected'));
  });

  it('keeps focus when no value control can receive it', async () => {
    const { controller, row } = await mount(`<div ${target}><input disabled><input hidden></div>`);
    const previous = document.activeElement;

    controller.focusFilterValueIfPossible(row);

    expect(vi.getTimerCount()).toBe(0);
    await vi.advanceTimersByTimeAsync(300);
    expect(document.activeElement).toBe(previous);
  });

  it('keeps focus that moved into the row before the deferred focus', async () => {
    const { controller, row } = await mount(`<input id="expected" ${target}><input id="picker">`, { noValue: true });
    const picker = ctx.container.querySelector<HTMLInputElement>('#picker')!;

    controller.focusFilterValueIfPossible(row);
    picker.focus();
    await vi.advanceTimersByTimeAsync(300);

    expect(document.activeElement).toBe(picker);
  });

  it.each(['removed', 'hidden', 'disabled'])('does not focus a target that becomes %s', async (change) => {
    const { controller, row } = await mount(`<input id="expected" ${target}>`);
    const expected = ctx.container.querySelector<HTMLInputElement>('#expected')!;
    const previous = document.activeElement;
    const focus = vi.spyOn(expected, 'focus');

    controller.focusFilterValueIfPossible(row);
    if (change === 'removed') expected.remove();
    if (change === 'hidden') row.hidden = true;
    if (change === 'disabled') expected.disabled = true;
    await vi.advanceTimersByTimeAsync(300);

    expect(focus).not.toHaveBeenCalled();
    expect(document.activeElement).toBe(previous);
  });
});
