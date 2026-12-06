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

import { Component, ComponentRef, Input } from '@angular/core';
import { JsonPipe } from '@angular/common';
import { ComponentFixture, TestBed } from '@angular/core/testing';
import { onTestFinished, vi } from 'vitest';

import { defineTestCustomElement, TestCustomElement } from 'core-app/shared/helpers/angular/custom-element.spec-helper';
import { ICKEditorContext } from 'core-app/shared/components/editor/components/ckeditor/ckeditor.types';

import { PathHelperService } from 'core-app/core/path-helper/path-helper.service';
import { HalResourceService } from 'core-app/features/hal/services/hal-resource.service';
import { ToastService } from 'core-app/shared/components/toaster/toast.service';
import { I18nService } from 'core-app/core/i18n/i18n.service';
import { States } from 'core-app/core/states/states.service';
import { CkeditorAugmentedTextareaComponent } from './ckeditor-augmented-textarea.component';

describe('CkeditorAugmentedTextareaComponent', () => {
  let fixture:ComponentFixture<CkeditorAugmentedTextareaComponent>;
  let component:CkeditorAugmentedTextareaComponent;

  beforeEach(async () => {
    await TestBed.configureTestingModule({
      declarations: [CkeditorAugmentedTextareaComponent],
      providers: [
        { provide: PathHelperService, useValue: {} },
        { provide: HalResourceService, useValue: {} },
        { provide: ToastService, useValue: {} },
        { provide: I18nService, useValue: { t: (key:string) => key } },
        { provide: States, useValue: {} },
      ],
    })
      // Skip the real template (op-ckeditor and friends) — this skeleton only
      // exercises the refresh listener, not the editor itself.
      .overrideComponent(CkeditorAugmentedTextareaComponent, { set: { template: '' } })
      .compileComponents();

    // No detectChanges() → ngOnInit does not run, so no CKEditor instance is created.
    fixture = TestBed.createComponent(CkeditorAugmentedTextareaComponent);
    component = fixture.componentInstance;
  });

  afterEach(() => vi.restoreAllMocks());

  it('flushes to the textarea when a refresh beforeSnapshot event fires', () => {
    const form = document.createElement('form');
    component.formElement = form;
    const sync = vi.spyOn(component, 'syncToTextarea').mockImplementation(() => undefined);

    (component as unknown as { registerRefreshSyncListener():void }).registerRefreshSyncListener();
    form.dispatchEvent(new Event('refresh-on-form-changes:beforeSnapshot'));

    expect(sync).toHaveBeenCalledTimes(1);
  });

  it('labels the editor by the label of a textarea whose id is not a CSS identifier', () => {
    const container = document.createElement('div');
    container.innerHTML = `
      <label for="meeting_agenda_item.notes">Notes</label>
      <textarea id="meeting_agenda_item.notes"></textarea>
      <div id="editor"><div class="ck-content" aria-label="Rich text editor"></div></div>
    `;
    document.body.append(container);
    onTestFinished(() => container.remove());
    component.element = container.querySelector('#editor')!;
    fixture.componentRef.setInput('textAreaId', 'meeting_agenda_item.notes');
    component.wrappedTextArea = container.querySelector('textarea')!;

    (component as unknown as { setLabel():void }).setLabel();

    expect(container.querySelector('.ck-content')).toHaveAccessibleName('Notes');
  });

  describe('form submit interception', () => {
    let form:HTMLFormElement;
    let sync:ReturnType<typeof vi.spyOn>;
    let saveForm:ReturnType<typeof vi.spyOn>;

    beforeEach(() => {
      form = document.createElement('form');
      component.formElement = form;
      sync = vi.spyOn(component, 'syncToTextarea').mockImplementation(() => undefined);
      saveForm = vi.spyOn(component, 'saveForm').mockResolvedValue(undefined);
      (component as unknown as { registerFormSubmitListener():void }).registerFormSubmitListener();
    });

    it('delegates to saveForm when submit is not already prevented', () => {
      const event = new SubmitEvent('submit', { cancelable: true, bubbles: true });
      form.dispatchEvent(event);

      expect(event.defaultPrevented).toBe(true);
      expect(saveForm).toHaveBeenCalledWith(event);
      expect(sync).not.toHaveBeenCalled();
    });

    it('only syncs when another handler already prevented default', () => {
      const event = new SubmitEvent('submit', { cancelable: true, bubbles: true });
      event.preventDefault();
      form.dispatchEvent(event);

      expect(saveForm).not.toHaveBeenCalled();
      expect(sync).toHaveBeenCalledTimes(1);
    });
  });
});

@Component({
  selector: 'op-ckeditor',
  template: '<span class="context">{{ context | json }}</span>',
  imports: [JsonPipe],
})
class OpCkeditorStubComponent {
  @Input() context:ICKEditorContext;

  @Input() content:string;
}

@Component({ selector: 'op-attachments', template: '' })
class OpAttachmentsStubComponent {
  @Input() resource:unknown;

  @Input() destroyImmediately:boolean;
}

describe('CkeditorAugmentedTextareaComponent as a custom element', () => {
  const createHalResource = vi.fn((json:Record<string, unknown>) => ({ ...json }));
  const resource = { id: '5', attachments: { elements: [] } };
  let custom:TestCustomElement;
  let textArea:HTMLTextAreaElement;

  async function define(attributes:Record<string, string|null> = {}) {
    custom = await defineTestCustomElement(CkeditorAugmentedTextareaComponent, { 'text-area-id': 'editor_text', ...attributes });
  }

  const instance = () => (custom.element as unknown as {
    ngElementStrategy:{ componentRef:ComponentRef<CkeditorAugmentedTextareaComponent> };
  }).ngElementStrategy.componentRef.instance;
  const context = () => JSON.parse(custom.element.querySelector('op-ckeditor .context')?.textContent ?? 'null') as ICKEditorContext;

  beforeEach(() => {
    createHalResource.mockClear();
    textArea = document.createElement('textarea');
    textArea.id = 'editor_text';
    textArea.name = 'page[text]';
    document.body.append(textArea);

    const registerFormSubmitListener = vi.spyOn(
      CkeditorAugmentedTextareaComponent.prototype as unknown as { registerFormSubmitListener():void },
      'registerFormSubmitListener',
    ).mockImplementation(() => undefined);
    const registerRefreshSyncListener = vi.spyOn(
      CkeditorAugmentedTextareaComponent.prototype as unknown as { registerRefreshSyncListener():void },
      'registerRefreshSyncListener',
    ).mockImplementation(() => undefined);
    onTestFinished(() => {
      registerFormSubmitListener.mockRestore();
      registerRefreshSyncListener.mockRestore();
      custom?.element.remove();
      textArea.remove();
    });

    TestBed.configureTestingModule({
      declarations: [CkeditorAugmentedTextareaComponent],
      imports: [OpCkeditorStubComponent, OpAttachmentsStubComponent],
      providers: [
        { provide: PathHelperService, useValue: {} },
        { provide: HalResourceService, useValue: { createHalResource } },
        { provide: ToastService, useValue: {} },
        { provide: I18nService, useValue: { t: (key:string) => key } },
        { provide: States, useValue: {} },
      ],
    });
  });

  it('wraps the textarea given by text-area-id', async () => {
    await define();

    expect(textArea).not.toBeVisible();
    expect(context()).toMatchObject({ type: 'full', field: 'page[text]', removePlugins: [], additionalToolbarItems: [] });
    expect(context().macros).toBeUndefined();
    expect(instance().turboMode()).toBe(false);
  });

  it('passes preview-context, storage-key and editor-type to the editor', async () => {
    await define({ 'preview-context': '/api/v3/projects/1', 'storage-key': 'wiki-1', 'editor-type': 'constrained' });

    expect(context()).toMatchObject({ previewContext: '/api/v3/projects/1', storageKey: 'wiki-1', type: 'constrained' });
  });

  it('falls back to the full editor for an unknown editor-type', async () => {
    await define({ 'editor-type': 'fancy' });

    expect(context().type).toBe('full');
  });

  it('parses remove-plugins and additional-toolbar-items JSON arrays', async () => {
    await define({ 'remove-plugins': '["Table"]', 'additional-toolbar-items': '["horizontalLine"]' });

    expect(context()).toMatchObject({ removePlugins: ['Table'], additionalToolbarItems: ['horizontalLine'] });
  });

  it.each([
    ['', true],
    ['true', true],
    ['wiki', 'wiki'],
    ['resource', 'resource'],
    ['none', 'none'],
    ['["OPMacroToc"]', ['OPMacroToc']],
    [' wiki ', 'wiki'],
    ['\n  ["OPMacroToc"]', ['OPMacroToc']],
  ])('reads macros="%s"', async (value, expected) => {
    await define({ macros: value });

    expect(context().macros).toEqual(expected);
  });

  it('leaves macros out with macros="false"', async () => {
    await define({ macros: 'false' });

    expect(context().macros).toBeUndefined();
  });

  it('turns on turbo mode with turbo-mode', async () => {
    await define({ 'turbo-mode': '' });

    expect(instance().turboMode()).toBe(true);
  });

  it('builds a HalResource from the resource JSON and lists its attachments', async () => {
    await define({ resource: JSON.stringify(resource) });

    expect(createHalResource).toHaveBeenCalledWith(resource, true);
    expect(context().resource).toEqual(resource);
    expect(custom.element.querySelector('op-attachments')).not.toBeNull();
    expect(custom.element.querySelector('fieldset')).not.toBeNull();
  });

  it('hides the attachments with show-attachments="false"', async () => {
    await define({ resource: JSON.stringify(resource), 'show-attachments': 'false' });

    expect(custom.element.querySelector('op-attachments')).toBeNull();
  });

  it('renders Primer attachments with primerized', async () => {
    await define({ resource: JSON.stringify(resource), primerized: '' });

    expect(custom.element.querySelector('.FormControl-label')).toHaveTextContent('js.label_attachments');
    expect(custom.element.querySelector('fieldset')).toBeNull();
  });
});
