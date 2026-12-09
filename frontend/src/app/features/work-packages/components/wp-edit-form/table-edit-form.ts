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

import { Injector } from '@angular/core';
import { Subscription } from 'rxjs';
import { filter } from 'rxjs/operators';
import { QueryClient } from '@tanstack/angular-query';
import { ResourceChangeset } from 'core-app/shared/components/fields/changeset/resource-changeset';
import { ResourceChangesetCommit } from 'core-app/shared/components/fields/edit/services/hal-resource-editing.service';
import { takeUntilDestroyed } from '@angular/core/rxjs-interop';
import { onDestroySafely, runCleanup } from 'core-app/shared/helpers/angular/owned-ui-cleanup';
import { EditActivationCancelled } from 'core-app/shared/components/fields/edit/edit-form/edit-activation-cancelled';
import { States } from 'core-app/core/states/states.service';
import { IFieldSchema } from 'core-app/shared/components/fields/field.base';

import { EditFieldHandler } from 'core-app/shared/components/fields/edit/editing-portal/edit-field-handler';
import {
  WorkPackageViewColumnsService,
} from 'core-app/features/work-packages/routing/wp-view-base/view-services/wp-view-columns.service';
import { EditingPortalService } from 'core-app/shared/components/fields/edit/editing-portal/editing-portal-service';
import {
  CellBuilder,
  tdClassName,
} from 'core-app/features/work-packages/components/wp-fast-table/builders/cell-builder';
import { WorkPackageTable } from 'core-app/features/work-packages/components/wp-fast-table/wp-fast-table';
import { EditForm } from 'core-app/shared/components/fields/edit/edit-form/edit-form';
import { editModeClassName } from 'core-app/shared/components/fields/edit/edit-field.component';
import { WorkPackageResource } from 'core-app/features/hal/resources/work-package-resource';
import { LazyInject } from 'core-app/shared/helpers/angular/lazy-inject.decorator';
import { editFieldContainerClass } from 'core-app/shared/components/fields/display/display-field-renderer';
import { WorkPackagesListService } from 'core-app/features/work-packages/components/wp-list/wp-list.service';
import { FocusPosition, samePosition } from 'core-app/features/work-packages/components/wp-fast-table/handlers/state/keyboard/focus-position';
import { insideGrid, insideGridContent } from '../wp-fast-table/handlers/state/keyboard/roving-tabindex';
import { inlineCreateRowKey } from '../wp-fast-table/row-keys';
import isNewResource from 'core-app/features/hal/helpers/is-new-resource';

export const activeFieldContainerClassName = 'inline-edit--active-field';
export const activeFieldClassName = 'inline-edit--field';

export class TableEditForm extends EditForm<WorkPackageResource> {
  @LazyInject() public wpTableColumns:WorkPackageViewColumnsService;

  @LazyInject() public states:States;

  @LazyInject() public editingPortalService:EditingPortalService;

  @LazyInject() wpListService:WorkPackagesListService;

  private readonly origins = new Map<string, FocusPosition>();

  private readonly userActivations = new Set<string>();

  private submittedOrigin:FocusPosition|null = null;

  private submittedPosition:FocusPosition|null = null;

  private stopped = false;

  // Use cell builder to reset edit fields
  private cellBuilder = new CellBuilder(this.injector, this.table.configuration);

  // Subscription
  private resourceSubscription:Subscription = this
    .table
    .rowSource
    .changes$
    .pipe(
      filter((workPackage) => workPackage.id === this.workPackageId),
      takeUntilDestroyed(this.table.destroyRef),
    )
    .subscribe((workPackage) => { this.resource = workPackage; });

  constructor(
    public injector:Injector,
    public table:WorkPackageTable,
    public workPackageId:string,
    public classIdentifier:string,
  ) {
    super(injector);
    this.resource = table.rowSource.row(workPackageId) ?? this.states.workPackages.get(workPackageId).value!;
  }

  protected override prepareSave():(change:ResourceChangeset<WorkPackageResource>) => Promise<ResourceChangesetCommit<WorkPackageResource>> {
    const save = super.prepareSave();
    const queryClient = this.injector.get(QueryClient);
    const rowSource = this.table.rowSource;

    // Built without an observer, so that the settled mutation is collected instead of retaining this form.
    return (change) => queryClient.getMutationCache().build(queryClient, {
      mutationKey: ['work-packages', 'save', this.workPackageId],
      mutationFn: () => save(change),
      onSuccess: (commit:ResourceChangesetCommit<WorkPackageResource>) => {
        if (rowSource.row(commit.resource.id!)) rowSource.put(commit.resource);
      },
    }).execute(undefined);
  }

  destroy() {
    Object.values(this.activeFields).forEach((field) => {
      if (this.table.destroyed) runCleanup(() => field.deactivate(false));
      else field.deactivate(false);
    });
    this.resourceSubscription.unsubscribe();
  }

  public stop():void {
    this.stopped = true;
    this.destroy();
  }

  protected override get activationCancelled():boolean {
    return this.stopped || this.table.destroyed;
  }

  public override allowsFieldAutofocus(fieldName:string):boolean {
    return !insideGrid(this.table.scrollContainer, this.findContainer(fieldName) ?? null);
  }

  public findContainer(fieldName:string) {
    return this.rowContainer?.querySelector<HTMLElement>(`.${tdClassName}.${fieldName} .${editFieldContainerClass}`);
  }

  public findCell(fieldName:string) {
    return this.rowContainer?.querySelector<HTMLTableCellElement>(`.${tdClassName}.${fieldName}`);
  }

  public override async activate(fieldName:string, noWarnings = false, userInitiated = false):Promise<void|EditFieldHandler> {
    if (userInitiated) {
      this.userActivations.add(fieldName);
    }

    try {
      return await super.activate(fieldName, noWarnings);
    } finally {
      this.userActivations.delete(fieldName);
      if (!this.hasActiveFields()) {
        this.origins.clear();
      }
    }
  }

  public originFor(fieldName:string):FocusPosition|null {
    return this.origins.get(fieldName) ?? null;
  }

  public engageOrigin(fieldName:string):FocusPosition|null {
    return this.originOf(fieldName);
  }

  public activateField(form:EditForm, schema:IFieldSchema, fieldName:string, errors:string[]):Promise<EditFieldHandler> {
    return this.waitForContainer(fieldName)
      .then((cell) => {
        this.assertActivationActive();
        this.table.editing.forms[this.workPackageId] ??= this;
        if (this.userActivations.delete(fieldName)) {
          this.originOf(fieldName);
        }
        // Forcibly set the width since the edit field may otherwise
        // be given more width. Thereby preserve a minimum width of 150.
        // To avoid flickering content, the padding is removed, too.
        const td = this.findCell(fieldName)!;
        td.classList.add(editModeClassName);
        let width = td.offsetWidth;
        width = width > 150 ? width - 10 : 150;
        td.style.maxWidth = `${width}px`;
        td.style.width = `${width}px`;

        this.assertActivationActive();
        return this.editingPortalService.create(
          cell,
          this.injector,
          form,
          schema,
          fieldName,
          errors,
          this.table.destroyRef,
        );
      })
      .then((field) => {
        field.overlayMarker = (overlay) => {
          this.table.editing.markOverlay(overlay);
        };
        if (this.activationCancelled) {
          field.deactivate(false);
          throw new EditActivationCancelled();
        }
        return field;
      });
  }

  public reset(fieldName:string, focus?:boolean, userEnded = false, closing?:EditFieldHandler) {
    if (this.table.destroyed) return;
    const cell = this.findContainer(fieldName);
    const td = this.findCell(fieldName)!;

    if (cell) {
      this.mutateOwnRow(() => {
        td.style.width = '';
        td.style.maxWidth = '';
        this.cellBuilder.refresh(cell, this.resource, fieldName);
        td.classList.remove(editModeClassName);
      });

      if (focus || userEnded) {
        this.returnFocusFrom(fieldName, closing);
      }
    }

    this.origins.delete(fieldName);
  }

  private mutateOwnRow(change:() => void):void {
    if (isNewResource(this.resource)) {
      this.table.mutate(new Set([inlineCreateRowKey]), change);
    } else {
      this.table.mutateWorkPackages([this.resource.id!], change);
    }
  }

  public override async submit(fieldName?:string):Promise<WorkPackageResource> {
    const origin = fieldName ? this.originFor(fieldName) : null;
    this.submittedPosition = this.table.keyboardNavigation.position;
    const resource = await super.submit(fieldName);
    this.submittedOrigin = origin;
    return resource;
  }

  public override onSubmitComplete():void {
    const origin = this.submittedOrigin;
    this.submittedOrigin = null;
    if (origin && !this.table.destroyed && !this.hasActiveFields()) {
      this.table.keyboardNavigation.returnFocus(origin);
    }
  }

  public async requireVisible(fieldName:string):Promise<void> {
    this.assertActivationActive();
    // Query-form loading precedes the bounded DOM wait.
    await this.wpListService.conditionallyLoadForm();
    this.assertActivationActive();
    this.wpTableColumns.addColumn(fieldName);
    await this.waitForContainer(fieldName);
  }

  protected focusOnFirstError():void {
    if (this.table.destroyed) return;
    const element = this.rowContainer
      ?.querySelector<HTMLElement>(`.${activeFieldContainerClassName}.-error .${activeFieldClassName}`);
    if (!element) return;

    const handler = Object.values(this.activeFields).find((field) => field.element?.contains(element));
    if (!handler) {
      element.focus();
      return;
    }

    if (!this.validationMayFocus()) {
      this.table.keyboardNavigation.repaintCurrentPosition();
      return;
    }

    const navigation = this.table.keyboardNavigation;
    navigation.focusEditor(handler);
    navigation.repaintCurrentPosition();
  }

  private validationMayFocus():boolean {
    const current = this.table.keyboardNavigation.position;
    const submitted = this.submittedPosition;
    if (submitted && current && !samePosition(current, submitted)) return false;

    const active = document.activeElement;
    const resting = !active || active === document.body;
    return (resting && this.table.keyboardNavigation.retainsFocus)
      || insideGridContent(this.table.scrollContainer, active)
      || Object.values(this.activeFields).some((field) => field.owns(active));
  }

  /**
   * Load the resource form to get the current field schema with all
   * values loaded.
   * @param fieldName
   */
  protected loadFieldSchema(fieldName:string, noWarnings = false):Promise<IFieldSchema> {
    // We need to handle start/due date cases like they were combined dates
    if (['startDate', 'dueDate', 'date'].includes(fieldName)) {
      fieldName = 'combinedDate';
    }

    return super.loadFieldSchema(fieldName, noWarnings);
  }

  // Ensure the given field is visible.
  // We may want to look into MutationObserver if we need this in several places.
  private waitForContainer(fieldName:string):Promise<HTMLElement> {
    return new Promise<HTMLElement>((resolve, reject) => {
      if (this.activationCancelled) {
        reject(new EditActivationCancelled());
        return;
      }
      let interval:ReturnType<typeof setInterval>|undefined = undefined;
      let deadline:ReturnType<typeof setTimeout>|undefined = undefined;
      let unregister:() => void = () => undefined;
      const finish = (error?:Error, cell?:HTMLElement) => {
        clearInterval(interval);
        clearTimeout(deadline);
        unregister();
        if (error) reject(error);
        else resolve(cell!);
      };
      const check = () => {
        if (this.activationCancelled) {
          finish(new EditActivationCancelled());
          return;
        }
        const cell = this.findContainer(fieldName);
        if (cell) finish(undefined, cell);
      };
      interval = setInterval(check, 100);
      deadline = setTimeout(() => finish(new Error(`Timed out waiting for edit field ${fieldName}`)), 5000);
      unregister = onDestroySafely(this.table.destroyRef, () => finish(new EditActivationCancelled()));
      check();
    });
  }

  private originOf(fieldName:string):FocusPosition|null {
    const navigation = this.table.keyboardNavigation;
    const td = this.findCell(fieldName);
    if (!td) {
      return null;
    }

    const origin = navigation.positionOfCell(td);
    if (origin) {
      this.origins.set(fieldName, origin);
      navigation.recordPosition(origin);
    }
    return origin;
  }

  private returnFocusFrom(fieldName:string, closing?:EditFieldHandler):void {
    const origin = this.originFor(fieldName);
    if (origin) {
      this.table.keyboardNavigation.returnFocus(origin, closing);
    }
  }

  private get rowContainer() {
    return this.table.tableAndTimelineContainer.querySelector(`.${this.classIdentifier}-table`);
  }
}
