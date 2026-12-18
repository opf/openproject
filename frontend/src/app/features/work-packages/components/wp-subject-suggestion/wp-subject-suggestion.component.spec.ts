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

import { vi } from 'vitest';
import { Subject } from 'rxjs';
import { ApplicationRef } from '@angular/core';
import { ComponentFixture, TestBed } from '@angular/core/testing';
import { I18nService } from 'core-app/core/i18n/i18n.service';
import { AiSubjectSuggestionService, SubjectSuggestionError } from 'core-app/core/ai-actions/ai-subject-suggestion.service';
import { ToastService } from 'core-app/shared/components/toaster/toast.service';
import { EditFormComponent } from 'core-app/shared/components/fields/edit/edit-form/edit-form.component';
import { HalResourceEditingService } from 'core-app/shared/components/fields/edit/services/hal-resource-editing.service';
import { SchemaCacheService } from 'core-app/core/schemas/schema-cache.service';
import {
  WorkPackageSubjectSuggestionComponent,
} from 'core-app/features/work-packages/components/wp-subject-suggestion/wp-subject-suggestion.component';

interface IDeferred<T> {
  promise:Promise<T>;
  resolve:(value:T) => void;
  reject:(error:unknown) => void;
}

function deferred<T>():IDeferred<T> {
  let resolve!:(value:T) => void;
  let reject!:(error:unknown) => void;
  const promise = new Promise<T>((res, rej) => {
    resolve = res;
    reject = rej;
  });
  return { promise, resolve, reject };
}

const sleep = (ms:number) => new Promise((resolve) => { setTimeout(resolve, ms); });

interface IFieldHandler {
  focus:() => void;
  deactivate:() => void;
  onSubmit:() => Promise<unknown>;
}

const FIELD_TYPES:Record<string, string> = { subject: 'String', customField12: 'Formattable', customField14: 'String' };

class FakeHalEditing {
  readonly committedChanges = new Subject<{ resource:{ href:string } }>();

  readonly states = new Subject<FakeChangeset>();

  current?:FakeChangeset;

  recreate = false;

  changeForCalls = 0;

  constructor(private readonly resource:Record<string, unknown>) {}

  typedState() {
    return Object.defineProperty(
      { hasValue: () => !!this.current, values$: () => this.states },
      'value',
      { get: () => this.current },
    );
  }

  changeFor():FakeChangeset {
    this.changeForCalls += 1;
    if (!this.current || this.recreate) {
      this.put(new FakeChangeset(this, this.resource));
    }

    return this.current!;
  }

  put(changeset:FakeChangeset):void {
    this.current = changeset;
    this.states.next(changeset);
  }
}

class FakeChangeset {
  inFlight = false;

  writable = true;

  readonly state = { values$: () => this.editing.states };

  readonly schema = {
    isAttributeEditable: () => this.writable,
    availableAttributes: Object.keys(FIELD_TYPES),
    ofProperty: (name:string) => ({ type: FIELD_TYPES[name] }),
  };

  constructor(private readonly editing:FakeHalEditing, readonly projectedResource:Record<string, unknown>) {}

  setValue(key:string, value:unknown):void {
    this.projectedResource[key] = value;
    this.editing.states.next(this);
  }
}

class FakeEditForm {
  readonly activeFields:Record<string, IFieldHandler> = {};

  readonly fields:Record<string, { active:boolean }> = { subject: { active: false } };

  readonly activations = { started: 0, pending: 0, maxPending: 0 };

  openDelay = 5;

  constructor(
    readonly resource:Record<string, unknown>,
    private readonly editing:FakeHalEditing,
    private readonly region:HTMLElement,
  ) {}

  get change():FakeChangeset {
    return this.editing.changeFor();
  }

  async activate(name:string):Promise<IFieldHandler> {
    const { activations } = this;
    activations.started += 1;
    activations.pending += 1;
    activations.maxPending = Math.max(activations.maxPending, activations.pending);
    this.fields[name].active = true;
    await sleep(this.openDelay);
    const input = document.createElement('input');
    input.value = String(this.resource[name]);
    this.region.prepend(input);
    const handler:IFieldHandler = {
      focus: () => input.focus(),
      deactivate: () => {
        delete this.activeFields[name];
        input.remove();
        setTimeout(() => { this.fields[name].active = false; });
      },
      onSubmit: () => Promise.resolve(),
    };
    this.activeFields[name] = handler;
    setTimeout(() => input.focus(), 20);
    activations.pending -= 1;
    return handler;
  }

  async open(name:string):Promise<void> {
    await this.activate(name);
  }
}

describe('WorkPackageSubjectSuggestionComponent', () => {
  let fixture:ComponentFixture<WorkPackageSubjectSuggestionComponent>;
  let resource:Record<string, unknown>;
  let change:FakeChangeset;
  let editing:FakeHalEditing;
  let form:FakeEditForm;
  let suggestion:{
    available:ReturnType<typeof vi.fn>,
    suggest:ReturnType<typeof vi.fn>,
    contextKey:ReturnType<typeof vi.fn>,
  };
  let toast:{ addError:ReturnType<typeof vi.fn> };
  let contextKey:string;
  let region:HTMLElement;

  const button = () => region.querySelector<HTMLButtonElement>('[data-test-selector="op-wp-subject-suggestion"]');

  const settle = async () => {
    await sleep(80);
    await fixture.whenStable();
    fixture.detectChanges();
  };

  const rerender = () => {
    fixture.componentRef.changeDetectorRef.markForCheck();
    TestBed.inject(ApplicationRef).tick();
    fixture.detectChanges();
  };

  const render = async () => {
    fixture = TestBed.createComponent(WorkPackageSubjectSuggestionComponent);
    region.append(fixture.nativeElement as HTMLElement);
    fixture.detectChanges();
    await settle();
  };

  const startPending = async () => {
    const pending = deferred<string>();
    suggestion.suggest.mockReturnValue(pending.promise);
    await render();
    button()!.click();
    await settle();
    return pending;
  };

  beforeEach(() => {
    contextKey = 'work_package_id=123&type_id=1';
    resource = { id: '123', _type: 'WorkPackage', href: '/api/v3/work_packages/123', subject: 'Old subject' };
    editing = new FakeHalEditing(resource);
    change = new FakeChangeset(editing, resource);
    editing.current = change;
    region = document.createElement('div');
    document.body.append(region);
    form = new FakeEditForm(resource, editing, region);
    suggestion = { available: vi.fn().mockResolvedValue(true), suggest: vi.fn(), contextKey: vi.fn(() => contextKey) };
    toast = { addError: vi.fn() };

    TestBed.configureTestingModule({
      imports: [WorkPackageSubjectSuggestionComponent],
      providers: [
        { provide: I18nService, useValue: { t: (key:string) => key } },
        { provide: AiSubjectSuggestionService, useValue: suggestion },
        { provide: ToastService, useValue: toast },
        { provide: EditFormComponent, useValue: form },
        { provide: HalResourceEditingService, useValue: editing },
        { provide: SchemaCacheService, useValue: { state: () => ({ hasValue: () => true }), of: () => change.schema } },
      ],
    });
  });

  afterEach(() => region.remove());

  it('shows a labeled sparkle button when the suggestion is available', async () => {
    await render();

    expect(suggestion.available).toHaveBeenCalledWith(resource);
    expect(button()!.getAttribute('aria-labelledby') ?? button()!.getAttribute('aria-label')).toBeTruthy();
  });

  it('renders without creating a changeset, so pages without one do not loop', async () => {
    editing.current = undefined;
    editing.recreate = true;
    await render();
    TestBed.inject(ApplicationRef).tick();

    expect(button()).not.toBeNull();
    expect(editing.changeForCalls).toBe(0);
  });

  it.each([
    ['the suggestion is not available', () => suggestion.available.mockResolvedValue(false)],
    ['the subject is not writable', () => { change.writable = false; }],
  ])('hides the button when %s', async (_, setup) => {
    setup();
    await render();

    expect(button()).toBeNull();
  });

  it('writes the suggestion into the subject only, reopening an open subject field, and can be asked again', async () => {
    suggestion.suggest.mockResolvedValueOnce('First suggestion').mockResolvedValueOnce('Second suggestion');
    await render();

    button()!.click();
    await settle();

    expect(suggestion.suggest).toHaveBeenCalledWith(resource, ['customField12']);
    expect(resource.subject).toBe('First suggestion');
    expect(document.activeElement).toBe(region.querySelector('input'));

    button()!.click();
    await settle();

    expect(resource.subject).toBe('Second suggestion');
    expect(region.querySelectorAll('input')).toHaveLength(1);
    expect(form.activations).toMatchObject({ started: 2, maxPending: 1 });
    expect(Object.keys(resource)).toEqual(['id', '_type', 'href', 'subject']);
  });

  it('disables the button while a suggestion is generated', async () => {
    const pending = await startPending();

    expect(button()!.disabled).toBe(true);
    expect(button()!.getAttribute('aria-busy')).toBe('true');
    button()!.click();
    expect(suggestion.suggest).toHaveBeenCalledTimes(1);

    pending.resolve('Generated');
    await settle();

    expect(button()!.disabled).toBe(false);
  });

  it('shows the error of the server and keeps the subject', async () => {
    suggestion.suggest.mockRejectedValue(new SubjectSuggestionError('The AI service is busy.'));
    await render();

    button()!.click();
    await settle();

    expect(toast.addError).toHaveBeenCalledWith('The AI service is busy.');
    expect(resource.subject).toBe('Old subject');
  });

  it('flushes the open fields of the form before it reads the form values', async () => {
    const order:string[] = [];
    form.activeFields.description = {
      focus: vi.fn(),
      deactivate: vi.fn(),
      onSubmit: () => { order.push('flush'); return Promise.resolve(); },
    };
    suggestion.suggest.mockImplementation(() => { order.push('suggest'); return 'Fresh'; });
    await render();

    button()!.click();
    await settle();

    expect(order).toEqual(['flush', 'suggest']);
  });

  it.each([
    ['the project or type changed', () => { contextKey = 'project_id=1&type_id=2'; }],
    ['the subject was saved by hand', () => editing.committedChanges.next({ resource: { href: '/api/v3/work_packages/123' } })],
    ['the subject was edited by hand', () => change.setValue('subject', 'Typed by hand')],
  ])('drops a suggestion that arrives after %s', async (_, interfere) => {
    const pending = await startPending();

    interfere();
    pending.resolve('Stale');
    await settle();

    expect(resource.subject).not.toBe('Stale');
    expect(form.activations.started).toBe(0);
  });

  it('follows the save state: disabled and dropping results while saving, enabled again after a failed save', async () => {
    const pending = await startPending();

    change.inFlight = true;
    pending.resolve('Too late');
    await settle();
    rerender();

    expect(resource.subject).toBe('Old subject');
    expect(button()!.disabled).toBe(true);

    change.inFlight = false;
    rerender();
    await settle();

    expect(button()!.disabled).toBe(false);
  });

  it('does not let the autofocus of the reopened subject take the focus from another field', async () => {
    const pending = await startPending();
    const other = document.createElement('textarea');
    document.body.append(other);

    other.focus();
    pending.resolve('Generated');
    await settle();

    expect(resource.subject).toBe('Generated');
    expect(document.activeElement).toBe(other);
    other.remove();
  });

  it('waits for a subject field that is still opening instead of opening it a second time', async () => {
    const pending = await startPending();
    form.openDelay = 100;

    const opening = form.open('subject');
    pending.resolve('Generated');
    await opening;
    await settle();
    await settle();

    expect(form.activations).toMatchObject({ started: 2, maxPending: 1 });
    expect(resource.subject).toBe('Generated');
    expect(region.querySelectorAll('input')).toHaveLength(1);
  });

  it('stops after leaving the page while the open subject field closes', async () => {
    await form.open('subject');
    const pending = await startPending();

    pending.resolve('Generated');
    await sleep(0);
    fixture.destroy();
    await sleep(80);

    expect(resource.subject).toBe('Old subject');
    expect(form.activations.started).toBe(1);
  });

  it('shows no error and removes its document listeners once the component is gone', async () => {
    const pending = await startPending();
    const removed = vi.spyOn(document, 'removeEventListener');

    fixture.destroy();

    expect(removed.mock.calls.map(([type]) => type)).toEqual(expect.arrayContaining(['pointerdown', 'focusin']));
    pending.reject(new SubjectSuggestionError('Too late'));
    await sleep(0);
    expect(toast.addError).not.toHaveBeenCalled();
    removed.mockRestore();
  });
});
