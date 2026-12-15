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
import {
  renderStreamMessage,
  visit,
  type FrameElement,
  type TurboBeforeMorphAttributeEvent,
  type TurboBeforeMorphElementEvent,
} from '@hotwired/turbo';
import { debounce } from 'lodash-es';
import { escapeFilterValue } from 'core-stimulus/helpers/filter-helpers';
import {
  frameResponded,
  hideLoadingIndicator,
  showLoadingIndicator,
  withLoadingIndicator,
} from 'core-stimulus/helpers/request-helpers';
import { getMetaValue } from 'core-app/core/setup/globals/global-helpers';
import { endOfDayISO, startOfDayISO } from 'core-common/local-datetime';
import { PrimerMultiInputElement } from '@primer/view-components/app/lib/primer/forms/primer_multi_input';

interface PrimerTextFieldElement extends HTMLElement {
  inputElement:HTMLInputElement;
}

export interface InternalFilterValue {
  name:string;
  operator:string;
  value:string[];
}

type SerializedFilter = Record<string, { operator:string; values:unknown[] }>;

type FilterFunc<T> = (_value:T) => boolean;

// Marks a row the user added that holds no value yet. It is not part of any request, so a
// re-render of the form would hide it again; the morph guard keeps marked rows as they are.
const PENDING_ATTRIBUTE = 'data-filter-pending';

// Turbo's page snapshot keeps live control values, so a hidden row would otherwise still
// carry the draft the user typed and submit it the moment the filter is added again.
function resetControls(row:HTMLElement) {
  row.querySelectorAll<HTMLInputElement|HTMLSelectElement|HTMLTextAreaElement>('input, select, textarea').forEach((control) => {
    if (control instanceof HTMLSelectElement) {
      Array.from(control.options).forEach((option) => { option.selected = option.defaultSelected; });
    } else if (control instanceof HTMLInputElement && (control.type === 'checkbox' || control.type === 'radio')) {
      control.checked = control.defaultChecked;
    } else {
      control.value = control.defaultValue;
    }
  });
}

export default class FiltersFormController extends Controller {
  static targets = [
    'filterFormToggle',
    'filterForm',
    'simpleFilter',
    'filter',
    'addFilterSelect',
    'operator',
    'filterValueContainer',
    'days',
    'singleDay',
    'dateRange',
    'singleDatetime',
    'datetimeFrom',
    'datetimeTo',
    'simpleValue',
    'filtersInput',
    'filterCount',
  ];

  declare readonly filterFormToggleTarget:HTMLButtonElement;
  // The filter button has 2 counters, one is displayed and the other is for screen readers.
  declare readonly filterCountTargets:HTMLElement[];
  declare readonly filterFormTarget:HTMLFormElement;
  declare readonly simpleFilterTargets:HTMLElement[];
  declare readonly filterTargets:HTMLElement[];
  declare readonly addFilterSelectTarget:HTMLSelectElement;
  declare readonly operatorTargets:HTMLSelectElement[];
  declare readonly filterValueContainerTargets:HTMLElement[];
  declare readonly daysTargets:HTMLInputElement[];
  declare readonly singleDayTargets:HTMLInputElement[];
  declare readonly dateRangeTargets:HTMLInputElement[];
  declare readonly singleDatetimeTargets:HTMLInputElement[];
  declare readonly datetimeFromTargets:HTMLInputElement[];
  declare readonly datetimeToTargets:HTMLInputElement[];
  declare readonly simpleValueTargets:HTMLInputElement[];
  declare readonly filtersInputTarget:HTMLInputElement;

  declare readonly hasFilterFormToggleTarget:boolean;
  declare readonly hasFiltersInputTarget:boolean;

  static values = {
    displayFilters: { type: Boolean, default: false },
    outputFormat: { type: String, default: 'params' },
    turboStreamRequest: { type: Boolean, default: false },
    turboFrameRequest: String,
    clearButtonId: String,
    urlPathName: String,
    currentFilters: Array,
    resetParams: { type: Array, default: ['page'] },
  };

  declare displayFiltersValue:boolean;
  declare outputFormatValue:string;
  declare turboStreamRequestValue:boolean;
  declare readonly turboFrameRequestValue:string;
  declare readonly hasTurboFrameRequestValue:boolean;
  declare readonly clearButtonIdValue:string;
  declare urlPathNameValue:string;
  declare currentFiltersValue:SerializedFilter[];
  declare resetParamsValue:string[];
  declare hasFilterFormTarget:boolean;

  private formLoadedResolver:(() => void)|null = () => null;

  filterFormLoaded = new Promise<void>((resolve) => {
    this.formLoadedResolver = resolve;
  });

  private boundListener:() => void;
  private abortController?:AbortController;
  private sentFilters:string|null = null;
  private streamAbortController:AbortController|null = null;
  private rowRequests = new Map<string, AbortController>();

  initialize() {
    // Initialize runs anytime an element with a controller connected to the DOM for the first time
    this.boundListener = debounce(this.sendFormLive.bind(this), 300);
  }

  connect() {
    this.abortController = new AbortController();
    const { signal } = this.abortController;

    const clearButton = document.getElementById(this.clearButtonIdValue);
    clearButton?.addEventListener('click', (event) => this.clearInputWithButton(event), { signal });
    this.element.addEventListener('turbo:before-morph-element', this.keepPendingRows, { signal });
    this.element.addEventListener('turbo:before-morph-attribute', this.keepPendingOptionsTaken, { signal });
    document.addEventListener('turbo:before-cache', this.cancelRowRequests, { signal });

    // A restored page brings its markup back but not this controller's model, so a marker
    // already in the DOM here belongs to whoever was cached.
    this.pendingRows().forEach((row) => this.releasePendingRow(row, { hide: true }));
  }

  disconnect() {
    this.abortController?.abort();
    this.streamAbortController?.abort();
    this.rowRequests.forEach((request) => request.abort());
    this.rowRequests.clear();
  }

  addFilterSelectTargetConnected() {
    // This is used as an indicator that the filter form is loaded. Other targets could have been used
    // as well.
    if (this.formLoadedResolver) {
      this.formLoadedResolver();
      this.formLoadedResolver = null;
    }

    // Populate the hidden field with the current serialized filters so the
    // initial form state is submittable without any user interaction.
    if (this.hasFiltersInputTarget) {
      this.writeFiltersToHiddenInput();
    }
  }

  // Register and deregister change/input listeners on input elements to reload the page's frames on user input.
  // Using the target's methods rather than the shorter version in the controllers connect and disconnect function
  // as the filters themselves might be loaded later. If that is the case, they would not be known on connect.
  simpleValueTargetConnected(target:HTMLElement) {
    this.addChangeListener(target);
  }

  operatorTargetConnected(target:HTMLElement) {
    this.addChangeListener(target);
  }

  filterValueContainerTargetConnected(target:HTMLElement) {
    this.addChangeListener(target);
    const filterName = target.getAttribute('data-filter-name');
    if (filterName) {
      const operator = this.findTargetByName(filterName, this.operatorTargets);
      if (operator && this.operatorRequiresNoValue(operator)) {
        target.setAttribute('hidden', '');
      }
    }
  }

  daysTargetConnected(target:HTMLElement) {
    this.addChangeListener(target);
  }

  singleDayTargetConnected(target:HTMLElement) {
    this.addChangeListener(target);
    this.registerAngularPickerWithMultiInput(target, 'opce-basic-single-date-picker');
  }

  dateRangeTargetConnected(target:HTMLElement) {
    this.addChangeListener(target);
    this.registerAngularPickerWithMultiInput(target, 'opce-range-date-picker');
  }

  singleDatetimeTargetConnected(target:HTMLElement) {
    this.datetimeTargetConnected(target);
  }

  datetimeFromTargetConnected(target:HTMLElement) {
    this.datetimeTargetConnected(target);
  }

  datetimeToTargetConnected(target:HTMLElement) {
    this.datetimeTargetConnected(target);
  }

  private datetimeTargetConnected(target:HTMLElement) {
    this.addChangeListener(target);
    this.registerAngularPickerWithMultiInput(target, 'opce-basic-single-datetime-picker');
  }

  // angular_component_tag serializes @Input() bindings as JSON in data-* attributes, so the
  // Angular date picker wrapper's data-name holds a JSON-encoded value that primer-multi-input
  // cannot use to identify its child fields.  date_picker.html.erb therefore also sets
  // data-multi-input-name as a plain string with the intended field name.
  // This method is called when the Stimulus target connects, i.e. after Angular has already
  // bootstrapped the component and consumed its data-* attributes, so we can safely overwrite
  // data-name with the plain string from data-multi-input-name without interfering with Angular.
  // primer-multi-input.activateField() then uses data-name to show/hide the correct picker
  // when the filter operator changes.
  private registerAngularPickerWithMultiInput(target:HTMLElement, tagName:string) {
    const wrapper = target.closest<HTMLElement>(tagName);
    if (wrapper?.closest('primer-multi-input')) {
      const multiInputName = wrapper.getAttribute('data-multi-input-name');
      if (multiInputName) {
        wrapper.setAttribute('data-name', multiInputName);
      }
    }
  }

  simpleValueTargetDisconnected(target:HTMLElement) {
    this.removeChangeListener(target);
  }

  operatorTargetDisconnected(target:HTMLElement) {
    this.removeChangeListener(target);
  }

  filterValueContainerTargetDisconnected(target:HTMLElement) {
    this.removeChangeListener(target);
  }

  daysTargetDisconnected(target:HTMLElement) {
    this.removeChangeListener(target);
  }

  singleDayTargetDisconnected(target:HTMLElement) {
    this.removeChangeListener(target);
  }

  dateRangeTargetDisconnected(target:HTMLElement) {
    this.removeChangeListener(target);
  }

  singleDatetimeTargetDisconnected(target:HTMLElement) {
    this.removeChangeListener(target);
  }

  datetimeFromTargetDisconnected(target:HTMLElement) {
    this.removeChangeListener(target);
  }

  datetimeToTargetDisconnected(target:HTMLElement) {
    this.removeChangeListener(target);
  }

  filterFormTargetConnected()  {
    // Didn't really change, but we need to ensure that the visibility of the target is correct.
    // This is caused by there first being a skeleton form, which allows the user to already
    // toggle the visibility.
    this.displayFiltersValueChanged();
  }


  toggleDisplayFilters() {
    this.displayFiltersValue = !this.displayFiltersValue;
  }

  showDisplayFilters() {
    this.displayFiltersValue = true;
  }

  displayFiltersValueChanged() {
    if (this.hasFilterFormToggleTarget){
      this.toggleButtonActive();
      this.toggleFilterFormVisible();
    }
  }

  toggleButtonActive() {
    if (this.displayFiltersValue) {
      this.filterFormToggleTarget.setAttribute('aria-pressed', 'true');
    } else {
      this.filterFormToggleTarget.removeAttribute('aria-pressed');
    }
  }

  toggleFilterFormVisible() {
    if (this.hasFilterFormTarget) {
      this.filterFormTarget.classList.toggle('-expanded', this.displayFiltersValue);
    }
  }

  private get liveUpdatesEnabled():boolean {
    return this.turboStreamRequestValue || this.hasTurboFrameRequestValue || this.hasFiltersInputTarget;
  }

  private get turboFrame():FrameElement|null {
    return document.getElementById(this.turboFrameRequestValue) as FrameElement|null;
  }

  private addChangeListener(target:HTMLElement) {
    if (!this.liveUpdatesEnabled) { return; }

    if (target instanceof HTMLInputElement) {
      target.addEventListener('input', this.boundListener);
    } else {
      target.addEventListener('change', this.boundListener);
    }
  }

  private removeChangeListener(target:HTMLElement) {
    if (!this.liveUpdatesEnabled) { return; }

    if (target instanceof HTMLInputElement) {
      target.removeEventListener('input', this.boundListener);
    } else {
      target.removeEventListener('change', this.boundListener);
    }
  }

  addFilter(event:Event) {
    const filterName = (event.target as HTMLSelectElement).value;
    void this.addFilterByName(filterName);
  }

  async addFilterByName(filterName:string) {
    this.setFilterOptionTaken(filterName, true);
    this.addFilterSelectTarget.selectedIndex = 0;

    const selectedFilter = this.findTargetByName(filterName, this.filterTargets) ?? await this.loadFilterRow(filterName);
    if (!selectedFilter) return;

    selectedFilter.removeAttribute('hidden');
    selectedFilter.setAttribute(PENDING_ATTRIBUTE, '');

    this.focusFilterValueIfPossible(selectedFilter);

    this.sendFormLive();
  }

  private async loadFilterRow(filterName:string):Promise<HTMLElement|undefined> {
    const request = new AbortController();
    this.rowRequests.set(filterName, request);

    try {
      const row = await this.fetchFilterRow(filterName, request.signal);
      if (request.signal.aborted) return undefined;

      const loadedMeanwhile = this.findTargetByName(filterName, this.filterTargets);
      if (loadedMeanwhile) return loadedMeanwhile;

      const addFilterControl = this.addFilterSelectTarget.closest('.FormControl-spacingWrapper');
      if (row && addFilterControl) {
        addFilterControl.before(row);
        return row;
      }
    } catch (error:unknown) {
      if (request.signal.aborted) return undefined;

      console.error('Error:', error);
    } finally {
      if (this.rowRequests.get(filterName) === request) this.rowRequests.delete(filterName);
    }

    this.setFilterOptionTaken(filterName, false);
    return undefined;
  }

  private async fetchFilterRow(filterName:string, signal:AbortSignal):Promise<HTMLElement|null> {
    const rowsUrl = this.addFilterSelectTarget.dataset.rowsUrl;
    if (!rowsUrl) return null;

    const url = new URL(rowsUrl, window.location.href);
    url.searchParams.set('filter_row', filterName);

    const response = await fetch(url, { signal, headers: { Accept: 'text/html' } });
    if (!response.ok) return null;

    const template = document.createElement('template');
    template.innerHTML = await response.text();
    return template.content.querySelector<HTMLElement>(
      `[data-filter--filters-form-target="filter"][data-filter-name="${CSS.escape(filterName)}"]`,
    );
  }

  private readonly cancelRowRequests = () => {
    this.rowRequests.forEach((request, filterName) => {
      request.abort();
      this.setFilterOptionTaken(filterName, false);
    });
    this.rowRequests.clear();
  };

  focusFilterValueIfPossible(element:undefined|HTMLElement) {
    if (!element) return;

    const filterName = element.getAttribute('data-filter-name');
    if (!filterName) return;

    const operator = this.findTargetByName(filterName, this.operatorTargets);
    const container = this.findTargetByName(filterName, this.filterValueContainerTargets);
    const canFocus = (candidate:HTMLElement) => candidate.isConnected
      && !candidate.matches(':disabled, input[type="hidden"]')
      && !candidate.closest('[hidden], [inert]')
      && candidate.checkVisibility({ visibilityProperty: true });

    let target:HTMLElement|undefined;
    if (operator && this.operatorRequiresNoValue(operator)) {
      target = canFocus(operator) ? operator : undefined;
    } else if (container) {
      const controls = 'input, select, textarea, button';
      const candidates = [
        ...container.querySelectorAll<HTMLElement>('ng-select input'),
        ...container.querySelectorAll<HTMLElement>('button[aria-current="true"]'),
        ...(container.matches(controls) ? [container] : []),
        ...container.querySelectorAll<HTMLElement>(controls),
      ];
      target = candidates.find(canFocus);
    }

    if (target) {
      const destination = target;
      window.setTimeout(() => {
        if (element.contains(document.activeElement)) return;
        if (canFocus(destination)) destination.focus();
      }, 250);
    }
  }

  removeFilter({ params: { filterName } }:{ params:{ filterName:string } }) {
    const filterToRemove = this.findTargetByName(filterName, this.filterTargets);
    if (filterToRemove) {
      filterToRemove.setAttribute('hidden', '');
      filterToRemove.removeAttribute(PENDING_ATTRIBUTE);
    }
    this.setFilterOptionTaken(filterName, false);

    this.sendFormLive();
  }

  private setFilterOptionTaken(filterName:string, taken:boolean) {
    const option = Array.from(this.addFilterSelectTarget.options).find((candidate) => candidate.value === filterName);
    if (option) {
      option.disabled = taken;
    }
  }

  private pendingRows():HTMLElement[] {
    return this.filterTargets.filter((row) => row.hasAttribute(PENDING_ATTRIBUTE));
  }

  private releaseSubmittedPendingRows() {
    const submitted = new Set(this.parseFilters().map((filter) => filter.name));
    this.pendingRows()
      .filter((row) => submitted.has(row.dataset.filterName!))
      .forEach((row) => this.releasePendingRow(row, { hide: false }));
  }

  private releasePendingRow(row:HTMLElement, { hide }:{ hide:boolean }) {
    row.removeAttribute(PENDING_ATTRIBUTE);
    if (hide) {
      row.setAttribute('hidden', '');
      this.setFilterOptionTaken(row.dataset.filterName!, false);
      resetControls(row);
      this.showValueForOperator(row.dataset.filterName!);
    }
  }

  // Which picker is shown, and whether the value container is shown at all, follows the
  // operator through attributes that a reset of control values leaves untouched.
  private showValueForOperator(filterName:string) {
    const operator = this.findTargetByName(filterName, this.operatorTargets);
    if (operator) {
      this.setValueVisibility({ target: operator, params: { filterName } });
    }
  }

  // The server does not know a pending row, so its response would hide the row and put its
  // operator, draft value and active picker back to defaults. The row is left out of the morph.
  private readonly keepPendingRows = (event:TurboBeforeMorphElementEvent) => {
    const target = event.target as HTMLElement;

    if (this.filterTargets.includes(target) && target.hasAttribute(PENDING_ATTRIBUTE)) {
      event.preventDefault();
    }
  };

  private readonly keepPendingOptionsTaken = (event:TurboBeforeMorphAttributeEvent) => {
    const { attributeName } = event.detail;
    const target = event.target as HTMLElement;

    const keepsOptionTaken = attributeName === 'disabled'
      && target instanceof HTMLOptionElement
      && target.closest('select') === this.addFilterSelectTarget
      && this.pendingRows().some((row) => row.dataset.filterName === target.value);

    if (keepsOptionTaken) {
      event.preventDefault();
    }
  };

  clearInputWithButton(event:MouseEvent) {
    // Primer does not trigger an input event when clearing the value of the input field unless
    // it is focused. This handler will find the sibling input of the clear button inside the
    // PrimerTextField and triggers the input in order to notify the auto-reloading filter mechanism.
    const element = event.currentTarget as HTMLElement;
    const primerTextField = element.closest<PrimerTextFieldElement>('primer-text-field')!;
    const inputElement = primerTextField.inputElement;

    const inputEvent = new Event('input', {
      bubbles: true,
      cancelable: true,
    });
    inputElement.dispatchEvent(inputEvent);
  }

  private updateFilterCounter() {
    const filterCount = this.parseFilters().length;
    this.filterCountTargets.forEach((counter) => {
      counter.textContent = `${filterCount}`;
      counter.hidden = filterCount === 0;
    });
  }

  // Driven by the `data-value-fields` table that `Filters::Inputs::DateForm` emits on the value container.
  private valueField(valueContainer:HTMLElement|undefined, operator:string|undefined):string|undefined {
    const fields = JSON.parse(valueContainer?.dataset.valueFields ?? '{}') as Record<string, string>;

    return operator ? fields[operator] : undefined;
  }

  // Whether the operator currently selected in `operatorElement` declares
  // itself value-less. Driven by the `data-no-value` attribute that
  // `Filters::Inputs::BaseFilterForm#add_operator` emits on each `<option>`
  // whose `Operator.requires_value?` is false — keeps the symbol list in
  // one place (Ruby) instead of duplicating it here.
  private operatorRequiresNoValue(operatorElement:HTMLSelectElement):boolean {
    return operatorElement.selectedOptions[0]?.hasAttribute('data-no-value') ?? false;
  }

  setValueVisibility({ target, params: { filterName } }:{ target:HTMLSelectElement, params:{ filterName:string } }) {
    const selectedOperator = target.value;
    const valueContainer = this.findTargetByName(filterName, this.filterValueContainerTargets);
    if (valueContainer) {
      if (this.operatorRequiresNoValue(target)) {
        valueContainer.setAttribute('hidden', '');
      } else {
        valueContainer.removeAttribute('hidden');
      }

      const field = this.valueField(valueContainer, selectedOperator);
      if (field) {
        valueContainer.querySelector<PrimerMultiInputElement>('primer-multi-input')?.activateField(field);
      }
    }
  }

  serializedFiltersWith(additions:InternalFilterValue[] = [], { except }:{ except?:string } = {}):string {
    const filters = this.currentFilters().filter((filter) => filter.name !== except);
    return this.buildFiltersParam([...filters, ...additions]);
  }

  private currentFilters():InternalFilterValue[] {
    // Owned filters are filters that we see in this form,
    // and those we want to update with the actual value present in the filter form
    const ownedFilterNames = new Set(
      [...this.simpleFilterTargets, ...this.filterTargets]
        .map((filter) => filter.getAttribute('data-filter-name'))
        .filter((name):name is string => name !== null),
    );

    // Unowned filter might be additional information, keys, params that we do not know in this form
    // we will simply reflect them again so they do not change.
    const unownedFilters = this.currentFiltersValue.flatMap((filter) => (
      Object.entries(filter).map(([name, options]) => ({
        name,
        operator: options.operator,
        value: options.values.map(String),
      }))
    )).filter((filter) => !ownedFilterNames.has(filter.name));

    return [...unownedFilters, ...this.parseFilters()];
  }

  // Public entrypoint for the autocomplete/list filter hidden fields
  autocompleteSendForm() {
    this.sendFormLive();
  }

  // Only for change/input listeners that stay bound regardless of whether live updates are
  // enabled (e.g. the "add filter"/"remove filter" buttons). The plain form submit action
  // must always call sendForm() directly.
  private sendFormLive() {
    if (this.liveUpdatesEnabled) {
      this.updateFilterCounter();
      this.sendForm();
    }
  }

  sendForm() {
    this.releaseSubmittedPendingRows();

    // When we want the filter content to be written to a hidden input, do this.
    // When we do not also want the turbo requests, we can exit early here. Otherwise the automatic redirect
    // would also be triggered. We do not want this in the case where we use the filter input in another form
    if (this.hasFiltersInputTarget) {
      this.writeFiltersToHiddenInput();

      if (!this.turboStreamRequestValue) {
        return;
      }
    }

    const params = new URLSearchParams(window.location.search);
    const newFilters = this.buildFiltersParam(this.currentFilters());

    if (newFilters === (this.sentFilters ?? params.get('filters') ?? '')) {
      // Some fields may be triggered via the input event and the change event too.
      // This early return will prevent firing request when the filter params are not changed.
      return;
    }

    this.resetParamsValue.forEach((parameter) => params.delete(parameter));

    if (newFilters) {
      params.set('filters', newFilters);
    } else {
      params.delete('filters');
    }

    const pathName = this.urlPathNameValue || window.location.pathname;
    const search = params.toString();
    const url = `${pathName}${search ? `?${search}` : ''}`;

    if (this.hasTurboFrameRequestValue) {
      void this.visitFrame(url, newFilters);
    } else if (this.turboStreamRequestValue) {
      void this.fetchStream(url, newFilters);
    } else {
      showLoadingIndicator();
      window.location.href = url;
    }
  }

  private visitFrame(url:string, newFilters:string):Promise<void> {
    // visit() snapshots the page for history; keep a previous request's indicator out of it.
    hideLoadingIndicator();
    visit(url, { frame: this.turboFrameRequestValue, action: 'advance' });
    this.sentFilters = newFilters;

    const { turboFrame } = this;
    const responded = turboFrame ? frameResponded(turboFrame) : Promise.resolve();
    const settled = responded.then(() => { this.sentFilters = null; });
    return withLoadingIndicator(settled);
  }

  private fetchStream(url:string, newFilters:string):Promise<void> {
    const { pathname, hash } = window.location;
    const browserUrl = `${pathname}${new URL(url, window.location.href).search}${hash}`;

    this.streamAbortController?.abort();
    const request = new AbortController();
    this.streamAbortController = request;
    this.sentFilters = newFilters;

    const response = fetch(url, { signal: request.signal, headers: { Accept: 'text/vnd.turbo-stream.html' } })
      .then(async (fetched) => {
        const html = await fetched.text();
        if (this.buildFiltersParam(this.currentFilters()) !== newFilters) return;

        renderStreamMessage(html);
        if (fetched.ok) {
          window.history.replaceState(window.history.state, '', browserUrl);
        }
      })
      .catch((error:unknown) => {
        if (request.signal.aborted) return;

        console.error('Error:', error);
      })
      .finally(() => {
        if (this.streamAbortController === request) this.sentFilters = null;
      });

    // A newer request owns the indicator once it has replaced this one.
    return withLoadingIndicator(response, () => this.streamAbortController === request);
  }

  private writeFiltersToHiddenInput() {
    this.filtersInputTarget.value = this.buildFiltersParam(this.currentFilters());
  }

  private parseFilters():InternalFilterValue[] {
    const filters:InternalFilterValue[] = [];
    filters.push(...this.parseSimpleFilters());
    filters.push(...this.parseAdvancedFilters());
    return filters;
  }

  private parseSimpleFilters():InternalFilterValue[] {
    const simpleFilters = this.simpleFilterTargets;
    const filters:InternalFilterValue[] = [];

    simpleFilters.forEach((filter) => {
      const name = filter.getAttribute('data-filter-name');
      const type = filter.getAttribute('data-filter-type');
      const operator = filter.getAttribute('data-filter-operator');
      if (name && type && operator) {
        // Quick filters carry an operator that always requires a value
        // (the inline search input).
        const value = this.parseFilterValue(filter, name, type, operator, false) as string[]|null;

        if (value) {
          filters.push({ name, operator, value });
        }
      }
    });
    return filters;
  }

  private parseAdvancedFilters():InternalFilterValue[] {
    const advancedFilters = this.filterTargets.filter((filter) => !filter.hasAttribute('hidden'));
    const filters:InternalFilterValue[] = [];

    advancedFilters.forEach((filter) => {
      const filterName = filter.getAttribute('data-filter-name')!;
      const filterType = filter.getAttribute('data-filter-type');
      const operatorTarget = this.findTargetByName(filterName, this.operatorTargets);
      const parsedOperator = operatorTarget?.value;
      const valueContainer = this.findTargetByName(filterName, this.filterValueContainerTargets);

      if (valueContainer && filterName && filterType && parsedOperator && operatorTarget) {
        const requiresNoValue = this.operatorRequiresNoValue(operatorTarget);
        const parsedValue = this.parseFilterValue(valueContainer, filterName, filterType, parsedOperator, requiresNoValue) as string[]|null;

        if (parsedValue) {
          filters.push({ name: filterName, operator: parsedOperator, value: parsedValue });
        }
      }
    });

    return filters;
  }

  private buildFilterString(filter:InternalFilterValue) {
    const valuesString = filter.value.length > 1 ? `[${filter.value.map((v) => `"${escapeFilterValue(v)}"`).join(',')}]` : `"${escapeFilterValue(filter.value[0])}"`;

    return `${filter.name} ${filter.operator} ${valuesString}`;
  }

  private buildFilterJSON(filter:InternalFilterValue) {
    return { [filter.name]: { operator: filter.operator, values: filter.value } };
  }

  private buildFiltersParam(filters:InternalFilterValue[]):string {
    if (this.outputFormatValue === 'json') {
      return JSON.stringify(filters.map((filter) => this.buildFilterJSON(filter)));
    }
    return filters.map((filter) => this.buildFilterString(filter)).join('&');
  }

  private readonly dateFilterTypes = ['datetime_past', 'datetime', 'date'];

  private readonly timestampFilterTypes = ['datetime_past', 'datetime'];

  private parseFilterValue(valueContainer:HTMLElement, filterName:string, filterType:string, operator:string, requiresNoValue:boolean) {
    const checkbox = valueContainer.querySelector<HTMLInputElement>('input[type="checkbox"]');

    if (checkbox) {
      return [checkbox.checked ? 't' : 'f'];
    }

    if (requiresNoValue) {
      return [];
    }

    if (valueContainer.dataset.filterAutocomplete === 'true') {
      const selected = valueContainer.querySelector<HTMLInputElement>('input[name="value"]')?.value ?? '';
      const values = selected.split(',').filter((value) => value !== '');
      return values.length > 0 ? values : null;
    }

    if (this.dateFilterTypes.includes(filterType)) {
      return this.parseDateFilterValue(valueContainer, filterName, operator, this.timestampFilterTypes.includes(filterType));
    }

    const hiddenField = valueContainer.querySelector<HTMLInputElement>('input[type="hidden"]');

    if (hiddenField) {
      return hiddenField.value ? [hiddenField.value] : null;
    }

    const value = this.findTargetByName(filterName, this.simpleValueTargets)?.value;

    if (value && value.length > 0) {
      return [value];
    }
    return null;
  }

  private parseDateFilterValue(valueContainer:HTMLElement, filterName:string, operator:string, timestamps:boolean) {
    let value:(string|undefined)[]|undefined;
    const field = this.valueField(valueContainer, operator);

    if (field === 'intDays') {
      const dateValue = this.findTargetByName(filterName, this.daysTargets)?.value;

      value = [dateValue].filter((v) => v !== '');
    } else if (field === 'singleDay') {
      const dateValue = this.findTargetByName(filterName, this.singleDayTargets)?.value ?? '';

      value = [timestamps ? this.dayStart(dateValue) : dateValue].filter((v) => v !== '');
    } else if (field === 'singleDatetime') {
      const datetimeValue = this.findTargetByName(filterName, this.singleDatetimeTargets)?.value ?? '';

      value = [datetimeValue].filter((v) => v !== '');
    } else if (field === 'datetimeRange') {
      const fromValue = this.findTargetByName(filterName, this.datetimeFromTargets)?.value ?? '';
      const toValue = this.findTargetByName(filterName, this.datetimeToTargets)?.value ?? '';

      value = fromValue === '' && toValue === '' ? [] : [fromValue, toValue];
    } else if (field === 'dateRange') {
      // The range picker renders an empty range as "-" (see Filters::Inputs::DateForm#between_dates_div).
      const rangeValue = this.findTargetByName(filterName, this.dateRangeTargets)?.value ?? '';
      const [fromValue = '', toValue = ''] = rangeValue === '-' ? [] : rangeValue.split(' - ');

      if (fromValue === '' && toValue === '') {
        value = [];
      } else {
        value = timestamps ? [this.dayStart(fromValue), this.dayEnd(toValue)] : [fromValue, toValue];
      }
    }
    if (value && value.length > 0) {
      return value;
    }
    return null;
  }

  private dayStart(date:string):string {
    return date ? startOfDayISO(date, getMetaValue('current_user', 'timeZone')) ?? '' : '';
  }

  private dayEnd(date:string):string {
    return date ? endOfDayISO(date, getMetaValue('current_user', 'timeZone')) ?? '' : '';
  }

  private findTargetByName<T extends HTMLElement>(
    filterName:string,
    targets:T[],
    targetFilter?:FilterFunc<T>,
  ):T | undefined {
    return this.findTargetBy(
      filterName,
      (target:T) => target.getAttribute('data-filter-name'),
      targets,
      targetFilter,
    );
  }

  private findTargetBy<T extends HTMLElement>(
    attributeValue:string,
    attributeGetter:(_target:T) => string | null,
    targets:T[],
    targetFilter?:FilterFunc<T>,
  ):T | undefined {
    return targets.find((target) => {
      return attributeGetter(target) === attributeValue && (!targetFilter || targetFilter(target));
    });
  }
}
