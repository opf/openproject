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

import { ChangeDetectionStrategy, Component, OnInit, inject } from '@angular/core';
import { HalResource } from 'core-app/features/hal/resources/hal-resource';
import { WorkPackageChangeset } from 'core-app/features/work-packages/components/wp-edit/work-package-changeset';
import isNewResource from 'core-app/features/hal/helpers/is-new-resource';
import {
  MultiSelectEditFieldComponent,
} from 'core-app/shared/components/fields/edit/field-types/multi-select-edit-field.component';
import { ValueOption } from 'core-app/shared/components/fields/edit/field-types/select-edit-field/select-edit-field.component';
import {
  CategoryAssigneeConflictService,
} from 'core-app/shared/components/fields/edit/field-types/categories-edit-field/category-assignee-conflict.service';
import {
  CategoryLike,
  needsAssigneeResolution,
  needsInitialResolution,
} from 'core-app/shared/components/fields/edit/field-types/categories-edit-field/category-assignee-conflict';

const hrefsOf = (value:unknown):string[] => [value ?? []].flat()
  .map((category) => (category as { href?:string|null }).href)
  .filter((href):href is string => !!href);

const idFromHref = (href:string):string => href.split('/').pop() ?? '';

/**
 * Edit field for the category attribute of work packages, which is a single
 * value or a collection depending on the multiple categories setting.
 *
 * Adding a category may imply a default assignee. The field resolves that
 * before the change is saved, so the chosen assignee is visible in the form.
 */
@Component({
  templateUrl: './categories-edit-field.component.html',
  changeDetection: ChangeDetectionStrategy.OnPush,
  standalone: false,
})
export class CategoriesEditFieldComponent extends MultiSelectEditFieldComponent implements OnInit {
  private readonly conflicts = inject(CategoryAssigneeConflictService);

  private openingHrefs:string[] = [];

  private resolution:Promise<void>|null = null;

  private generation = 0;

  private submitKey = '';

  private submitRun:Promise<void> = Promise.resolve();

  override ngOnInit():void {
    super.ngOnInit();
    this.handler.registerOnSubmit(() => (this.isNewWorkPackage ? (this.resolution ?? Promise.resolve()) : this.resolveOnSubmit()));

    if (this.isNewWorkPackage) {
      void this.valuesLoaded.then(() => {
        if (this.componentDestroyed) return;

        const assignee = this.resource.assignee as { href?:string|null }|null|undefined;
        if (needsInitialResolution(assignee?.href, (this.change as WorkPackageChangeset).assigneeSettled)) {
          this.startResolution(this.selectedCategories());
        }
      });
    }
  }

  override ngOnDestroy():void {
    super.ngOnDestroy();
    this.generation += 1;
  }

  private get isNewWorkPackage():boolean {
    return this.change instanceof WorkPackageChangeset && isNewResource(this.change.pristineResource);
  }

  public get allowMultiple():boolean {
    return this.schema.type?.startsWith('[]') ?? false;
  }

  public override get value() {
    const val = this.resource[this.name] as HalResource[]|HalResource|null|undefined;
    return Array.isArray(val) ? val[0] : val;
  }

  /** Adds an explicit "-" option in single value mode to unset the category. */
  private noValueOption:ValueOption = { name: this.text.placeholder, href: null };

  private selectableOptionsSource:unknown = null;

  private selectableOptionsBuilt:ValueOption[] = [];

  public get selectableOptions():HalResource[]|ValueOption[] {
    if (this.allowMultiple || this.required) {
      return this.availableOptions;
    }

    if (this.selectableOptionsSource !== this.availableOptions) {
      this.selectableOptionsSource = this.availableOptions;
      this.selectableOptionsBuilt = [this.noValueOption, ...(this.availableOptions as ValueOption[])];
    }

    return this.selectableOptionsBuilt;
  }

  public get model():ValueOption[]|ValueOption|null {
    if (this.allowMultiple) {
      return this.selectedOption;
    }

    const [selected] = this.buildSelectedOption();
    return selected?.href ? selected : null;
  }

  public set model(val:ValueOption[]|ValueOption|null) {
    const options = (val == null ? [] : [val].flat()).filter((option) => option.href != null);

    if (this.allowMultiple) {
      this.selectedOption = options;
      return;
    }

    const chosen = (this.availableOptions as ValueOption[]).find((option) => option.href === options[0]?.href);
    (this.resource as Record<string, unknown>)[this.name] = chosen ?? this.noValueOption;
  }

  public override onOpen():void {
    super.onOpen();
    this.openingHrefs = this.selectedHrefs();
  }

  public override onClose():void {
    if (this.allowMultiple && this.isNewWorkPackage) {
      this.startResolution(this.selectedCategories().filter((category) => !this.openingHrefs.includes(category.href!)));
    }
  }

  public onSelectionChange():void {
    if (this.allowMultiple) return;

    if (this.isNewWorkPackage) this.startResolution(this.selectedCategories());
    void this.handler.handleUserSubmit();
  }

  private startResolution(addedCategories:HalResource[]):void {
    this.openingHrefs = this.selectedHrefs();

    if (addedCategories.length === 0 || !this.change.isWritable('assignee')) return;

    const run:Promise<void> = (this.resolution ?? Promise.resolve())
      .then(() => this.resolveSafely(addedCategories))
      .finally(() => {
        if (this.resolution === run) this.resolution = null;
      });
    this.resolution = run;
  }

  private resolveOnSubmit():Promise<void> {
    const key = () => `${this.selectedHrefs().join(',')}|${this.currentAssigneeHref() ?? ''}`;

    if (key() !== this.submitKey) {
      this.submitKey = key();

      const pristine = hrefsOf(this.change.pristineResource[this.name]);
      const added = this.selectedCategories().filter((category) => !pristine.includes(category.href!));

      this.submitRun = added.length > 0 && this.change.isWritable('assignee')
        ? this.resolveSafely(added).finally(() => { this.submitKey = key(); })
        : Promise.resolve();
    }

    return this.submitRun;
  }

  private currentAssigneeHref():string|null|undefined {
    return (this.resource.assignee as { href?:string|null }|null|undefined)?.href;
  }

  private async resolveSafely(addedCategories:HalResource[]):Promise<void> {
    try {
      await this.resolveAssignee(addedCategories);
    } catch {
      if (this.change instanceof WorkPackageChangeset) this.change.markAssigneeSettled();
    }
  }

  private selectedHrefs():string[] {
    const val = this.resource[this.name] as HalResource[]|HalResource|null|undefined;
    return hrefsOf(val);
  }

  private async resolveAssignee(addedCategories:HalResource[]):Promise<void> {
    const assigneeHref = this.currentAssigneeHref();
    const project = this.resource.project as { href?:string|null }|null|undefined;

    if (!project?.href || !needsAssigneeResolution(addedCategories as CategoryLike[], assigneeHref)) return;

    this.generation += 1;
    const generation = this.generation;

    const outcome = await this.conflicts.resolve(
      idFromHref(project.href),
      this.selectedCategories().map((category) => idFromHref(category.href!)),
      assigneeHref ? idFromHref(assigneeHref) : null,
    );

    if (outcome.action !== 'none' && this.change instanceof WorkPackageChangeset) {
      this.change.markAssigneeSettled();
    }

    if (generation !== this.generation || this.componentDestroyed || this.currentAssigneeHref() !== assigneeHref) return;

    if (outcome.action === 'assign') {
      this.change.setValue('assignee', outcome.assignee);
      this.change.push();
    }
  }

  private selectedCategories():HalResource[] {
    const hrefs = this.selectedHrefs();
    return this.availableOptions.filter((option) => hrefs.includes(option.href!));
  }
}
