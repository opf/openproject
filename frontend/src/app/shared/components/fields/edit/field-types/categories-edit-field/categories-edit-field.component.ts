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

  override ngOnInit():void {
    super.ngOnInit();
    this.handler.registerOnSubmit(() => this.resolution ?? Promise.resolve());

    if (this.change instanceof WorkPackageChangeset && isNewResource(this.change.pristineResource)) {
      const change = this.change;
      void this.valuesLoaded.then(() => {
        if (this.componentDestroyed) return;

        const assignee = this.resource.assignee as { href?:string|null }|null|undefined;
        if (needsInitialResolution(assignee?.href, change.assigneeSettled)) {
          this.startResolution(this.selectedCategories());
        }
      });
    }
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
    if (this.allowMultiple) this.startResolution();
  }

  public onSelectionChange():void {
    if (this.allowMultiple) return;

    this.startResolution();
    void this.handler.handleUserSubmit();
  }

  private startResolution(addedCategories = this.addedCategories()):void {
    this.openingHrefs = this.selectedHrefs();

    if (addedCategories.length === 0 || !this.change.isWritable('assignee')) return;

    const run:Promise<void> = (this.resolution ?? Promise.resolve()).then(() => this.resolveAssignee(addedCategories)).finally(() => {
      if (this.resolution === run) this.resolution = null;
    });
    this.resolution = run;
  }

  private addedCategories():HalResource[] {
    return this.selectedCategories().filter((category) => !this.openingHrefs.includes(category.href!));
  }

  private selectedHrefs():string[] {
    const val = this.resource[this.name] as HalResource[]|HalResource|null|undefined;
    return [val ?? []].flat().map((category) => category.href).filter((href):href is string => !!href);
  }

  private async resolveAssignee(addedCategories:HalResource[]):Promise<void> {
    const assignee = this.resource.assignee as { href?:string|null }|null|undefined;
    const project = this.resource.project as { href?:string|null }|null|undefined;

    if (!project?.href || !needsAssigneeResolution(addedCategories as CategoryLike[], assignee?.href)) return;

    const outcome = await this.conflicts.resolve(
      idFromHref(project.href),
      this.selectedCategories().map((category) => idFromHref(category.href!)),
      assignee?.href ? idFromHref(assignee.href) : null,
    );

    if (outcome.action === 'assign') {
      this.change.setValue('assignee', outcome.assignee);
      this.change.push();
    }

    if (outcome.action !== 'none' && this.change instanceof WorkPackageChangeset && isNewResource(this.change.pristineResource)) {
      this.change.skipDefaultAssignee = true;
    }
  }

  private selectedCategories():HalResource[] {
    const hrefs = this.selectedHrefs();
    return this.availableOptions.filter((option) => hrefs.includes(option.href!));
  }
}
