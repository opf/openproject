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

import {
  ChangeDetectionStrategy,
  ChangeDetectorRef,
  Component,
  DestroyRef,
  ElementRef,
  OnInit,
  ViewEncapsulation,
  afterEveryRender,
  inject,
  signal,
} from '@angular/core';
import { takeUntilDestroyed } from '@angular/core/rxjs-interop';
import { filter } from 'rxjs/operators';
import { I18nService } from 'core-app/core/i18n/i18n.service';
import { ToastService } from 'core-app/shared/components/toaster/toast.service';
import { AiSubjectSuggestionService } from 'core-app/core/ai-actions/ai-subject-suggestion.service';
import { EditFormComponent } from 'core-app/shared/components/fields/edit/edit-form/edit-form.component';
import { HalResourceEditingService } from 'core-app/shared/components/fields/edit/services/hal-resource-editing.service';
import { PrimerIconButtonComponent } from 'core-app/shared/components/primer/icon-button.component';
import { SparkleFillIconComponent } from '@openproject/octicons-angular';
import { HalResource } from 'core-app/features/hal/resources/hal-resource';
import { ResourceChangeset } from 'core-app/shared/components/fields/changeset/resource-changeset';
import { SchemaCacheService } from 'core-app/core/schemas/schema-cache.service';

const SUBJECT = 'subject';
const SETTLE_INTERVAL = 25;
const SETTLE_LIMIT = 80;
const FOCUS_GUARD = 1000;

interface ISuggestionRequest {
  id:number;
  contextKey:string|null;
  subject:unknown;
  commits:number;
  left:boolean;
}

@Component({
  selector: 'op-wp-subject-suggestion',
  imports: [PrimerIconButtonComponent],
  template: `
    @if (available()) {
      <button
        primerIconButton
        type="button"
        [icon]="sparkleIcon"
        scheme="invisible"
        size="small"
        tooltip-direction="sw"
        data-test-selector="op-wp-subject-suggestion"
        [class.anim-pulse]="suggesting()"
        [label]="text.suggest"
        [disabled]="suggesting() || saving()"
        [attr.aria-busy]="suggesting()"
        (click)="suggest()"
      ></button>
    }
  `,
  styles: `
op-wp-subject-suggestion
  position: absolute
  top: 50%
  inset-inline-end: 0.25rem
  transform: translateY(-50%)

:has(> op-wp-subject-suggestion)
  position: relative

  input.inline-edit--field.op-input,
  .inline-edit--container.-no-label .inline-edit--display-field.subject
    padding-inline-end: 2.25rem
`,
  encapsulation: ViewEncapsulation.None,
  changeDetection: ChangeDetectionStrategy.OnPush,
})
export class WorkPackageSubjectSuggestionComponent implements OnInit {
  readonly available = signal(false);

  readonly suggesting = signal(false);

  readonly saving = signal(false);

  protected readonly sparkleIcon = SparkleFillIconComponent;

  private readonly I18n = inject(I18nService);

  readonly text = {
    suggest: this.I18n.t('js.work_packages.subject_suggestion.button'),
    failed: this.I18n.t('js.work_packages.subject_suggestion.failed'),
  };

  private readonly editForm = inject<EditFormComponent<HalResource>|null>(EditFormComponent, { optional: true });

  private readonly halEditing = inject(HalResourceEditingService);

  private readonly schemaCache = inject(SchemaCacheService);

  private readonly subjectSuggestion = inject(AiSubjectSuggestionService);

  private readonly toast = inject(ToastService);

  private readonly elementRef = inject<ElementRef<HTMLElement>>(ElementRef);

  private readonly cdRef = inject(ChangeDetectorRef);

  private readonly destroyRef = inject(DestroyRef);

  private readonly cleanups = new Set<() => void>();

  private destroyed = false;

  private commits = 0;

  private suggestionRequest = 0;

  private availabilityRequest = 0;

  constructor() {
    afterEveryRender(() => this.saving.set(this.inFlight));
    this.destroyRef.onDestroy(() => {
      this.destroyed = true;
      this.cleanups.forEach((cleanup) => cleanup());
    });
  }

  ngOnInit():void {
    void this.checkAvailability();
    const resource = this.editForm?.resource;
    if (resource?.href) {
      this.halEditing.typedState(resource).values$()
        .pipe(takeUntilDestroyed(this.destroyRef))
        .subscribe(() => { void this.checkAvailability(); });
    }
    this.halEditing.committedChanges
      .pipe(
        filter((commit) => commit.resource.href === this.editForm?.resource?.href),
        takeUntilDestroyed(this.destroyRef),
      )
      .subscribe(() => { this.commits += 1; });
  }

  get inFlight():boolean {
    return !!this.changeset?.inFlight;
  }

  private get changeset():ResourceChangeset<HalResource>|undefined {
    const resource = this.editForm?.resource;

    return resource?.href ? this.halEditing.typedState(resource).value : undefined;
  }

  private get projectedResource():HalResource|undefined {
    return this.changeset?.projectedResource ?? this.editForm?.resource;
  }

  private subjectWritable():boolean {
    const changeset = this.changeset;
    if (changeset) {
      return changeset.schema.isAttributeEditable(SUBJECT);
    }

    const resource = this.editForm?.resource;

    return !!resource && this.schemaCache.state(resource).hasValue() && this.schemaCache.of(resource).isAttributeEditable(SUBJECT);
  }

  async suggest():Promise<void> {
    const form = this.editForm;
    if (!form || this.suggesting() || this.inFlight) {
      return;
    }

    const userLeft = this.watchUserLeaving();
    this.suggesting.set(true);
    const request = this.startRequest();
    try {
      await Promise.all(Object.values(form.activeFields).map((handler) => handler.onSubmit()));
      request.subject = form.change.projectedResource.subject;
      const subject = await this.subjectSuggestion.suggest(form.change.projectedResource, this.longTextAttributes());
      request.left = userLeft();
      await this.writeSubject(request, subject);
    } catch (error) {
      if (this.isCurrent(request)) {
        this.toast.addError((error as Error).message || this.text.failed);
      }
    } finally {
      userLeft();
      if (!this.destroyed) {
        this.suggesting.set(false);
      }
    }
  }

  private startRequest():ISuggestionRequest {
    const resource = this.projectedResource!;

    return {
      id: ++this.suggestionRequest,
      contextKey: this.subjectSuggestion.contextKey(resource),
      subject: resource.subject,
      commits: this.commits,
      left: false,
    };
  }

  private async writeSubject(request:ISuggestionRequest, subject:string):Promise<void> {
    const form = this.editForm!;
    const focused = document.activeElement;
    if (!await this.until(request, () => !this.subjectOpening())) {
      return;
    }

    const active = form.activeFields[SUBJECT];
    if (active) {
      active.deactivate(false);
      if (!await this.until(request, () => !form.fields[SUBJECT]?.active && !form.activeFields[SUBJECT])) {
        return;
      }
    }

    if (request.left) {
      this.keepFocusAway(focused);
    }
    form.change.setValue(SUBJECT, subject);
    request.subject = subject;
    await form.activate(SUBJECT, true);

    if (!request.left && this.isCurrent(request) && this.focusStayedHere(focused)) {
      form.activeFields[SUBJECT]?.focus();
    }
  }

  private subjectOpening():boolean {
    return !!this.editForm!.fields[SUBJECT]?.active && !this.editForm!.activeFields[SUBJECT];
  }

  private async until(request:ISuggestionRequest, condition:() => boolean):Promise<boolean> {
    for (let attempt = 0; attempt < SETTLE_LIMIT && this.isCurrent(request) && !condition(); attempt += 1) {
      await new Promise((resolve) => { setTimeout(resolve, SETTLE_INTERVAL); });
    }

    return this.isCurrent(request) && condition();
  }

  private async checkAvailability():Promise<void> {
    const request = ++this.availabilityRequest;
    const resource = this.projectedResource;
    const available = !!resource
      && this.subjectWritable()
      && await this.subjectSuggestion.available(resource);
    if (request !== this.availabilityRequest || this.destroyed) {
      return;
    }

    this.available.set(available);
    this.cdRef.markForCheck();
  }

  private isCurrent(request:ISuggestionRequest):boolean {
    const resource = this.projectedResource;

    return !this.destroyed
      && !!resource
      && !this.inFlight
      && request.id === this.suggestionRequest
      && request.commits === this.commits
      && resource.subject === request.subject
      && this.subjectSuggestion.contextKey(resource) === request.contextKey;
  }

  private watchUserLeaving():() => boolean {
    const { region } = this;
    let left = false;
    const leave = (event:Event) => {
      left ||= !region.contains(event.target as Node);
    };

    const stop = this.listen({ pointerdown: leave, focusin: leave });

    return () => {
      stop();
      return left;
    };
  }

  private keepFocusAway(target:Element|null):void {
    const { region } = this;
    const restore = (event:Event) => {
      if (!region.contains(event.target as Node)) {
        return;
      }

      if (target instanceof HTMLElement && target !== document.body && target.isConnected) {
        target.focus();
      } else {
        (event.target as HTMLElement).blur();
      }
    };
    const stop = this.listen({ focusin: restore, pointerdown: () => stop() });
    const timer = setTimeout(stop, FOCUS_GUARD);
    this.cleanups.add(() => clearTimeout(timer));
  }

  private listen(handlers:Record<string, (event:Event) => void>):() => void {
    Object.entries(handlers).forEach(([type, handler]) => document.addEventListener(type, handler, true));
    const stop = () => {
      Object.entries(handlers).forEach(([type, handler]) => document.removeEventListener(type, handler, true));
      this.cleanups.delete(stop);
    };
    this.cleanups.add(stop);

    return stop;
  }

  private focusStayedHere(active:Element|null):boolean {
    return !active || active === document.body || this.region.contains(active);
  }

  private get region():HTMLElement {
    const host = this.elementRef.nativeElement;

    return host.parentElement ?? host;
  }

  private longTextAttributes():string[] {
    const { schema } = this.editForm!.change;

    return schema.availableAttributes
      .filter((attribute) => attribute.startsWith('customField') && schema.ofProperty(attribute)?.type === 'Formattable');
  }
}
