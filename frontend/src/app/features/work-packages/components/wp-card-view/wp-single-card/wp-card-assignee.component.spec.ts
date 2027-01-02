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

import { ChangeDetectorRef } from '@angular/core';
import { TestBed } from '@angular/core/testing';
import { HalResourceEditingService } from 'core-app/shared/components/fields/edit/services/hal-resource-editing.service';
import { HalResourceService } from 'core-app/features/hal/services/hal-resource.service';
import { ApiV3Service } from 'core-app/core/apiv3/api-v3.service';
import { WorkPackageNotificationService } from 'core-app/features/work-packages/services/notifications/work-package-notification.service';
import { ToastService } from 'core-app/shared/components/toaster/toast.service';
import { I18nService } from 'core-app/core/i18n/i18n.service';
import { WorkPackageResource } from 'core-app/features/hal/resources/work-package-resource';
import { WorkPackageCardAssigneeComponent } from './wp-card-assignee.component';

describe('WorkPackageCardAssigneeComponent', () => {
  const bob = { id: '7', name: 'Bob Builder', href: '/api/v3/users/7' };
  const anna = { id: '3', name: 'Anna Admin', href: '/api/v3/users/3' };

  let component:WorkPackageCardAssigneeComponent;
  let projected:Record<string, unknown>;
  let saved:unknown[];
  let errors:string[];
  let schema:Record<string, unknown>;

  beforeEach(() => {
    projected = {};
    saved = [];
    errors = [];
    schema = {
      assignee: {
        writable: true,
        required: false,
        allowedValues: { $link: { href: '/api/v3/projects/1/available_assignees' } },
      },
    };

    const change = {
      projectedResource: projected,
      getForm: () => Promise.resolve({ schema }),
      reset: () => undefined,
      push: () => undefined,
    };

    TestBed.configureTestingModule({
      providers: [
        {
          provide: HalResourceEditingService,
          useValue: {
            changeFor: () => change,
            save: () => {
              saved.push(projected.assignee);
              return Promise.resolve();
            },
          },
        },
        {
          provide: HalResourceService,
          useValue: { createHalResourceOfType: (_type:string, source:Record<string, unknown>) => ({ ...source }) },
        },
        { provide: ApiV3Service, useValue: { users: { id: (id:string) => ({ path: `/api/v3/users/${id}` }) } } },
        { provide: WorkPackageNotificationService, useValue: { showSave: () => undefined, handleRawError: () => undefined } },
        { provide: ToastService, useValue: { addError: (message:string) => errors.push(message) } },
        { provide: I18nService, useValue: { t: (key:string) => key } },
        { provide: ChangeDetectorRef, useValue: { markForCheck: () => undefined } },
      ],
    });

    component = TestBed.runInInjectionContext(() => new WorkPackageCardAssigneeComponent());
    component.workPackage = {
      id: '42',
      assignee: bob,
      project: { id: '1' },
    } as unknown as WorkPackageResource;
    projected.assignee = bob;
  });

  it('opens the autocompleter with the allowed assignees of the work package', async () => {
    await component.edit();

    expect(component.editing).toBe(true);
    expect(component.url).toBe('/api/v3/projects/1/available_assignees');
    expect(component.projectId).toBe('1');
  });

  it('stays closed and reports it when the assignee cannot be changed', async () => {
    schema.assignee = { writable: false };

    await component.edit();

    expect(component.editing).toBe(false);
    expect(errors).toEqual(['js.work_packages.message_work_package_read_only']);
  });

  it('saves another user and closes the autocompleter', async () => {
    await component.edit();

    component.onChange(anna);

    expect(component.editing).toBe(false);
    expect(saved).toEqual([expect.objectContaining({ href: anna.href })]);
  });

  it('does not save when the current assignee is chosen again', async () => {
    await component.edit();

    component.onChange(bob);

    expect(component.editing).toBe(false);
    expect(saved).toEqual([]);
  });

  it('unassigns when the selection is cleared', async () => {
    await component.edit();

    component.onChange(null);

    expect(saved).toEqual([null]);
  });

  it('keeps clicks and keys away from the card', () => {
    const event = new MouseEvent('click', { bubbles: true });
    let reachedCard = false;
    const card = document.createElement('div');
    const host = document.createElement('span');
    card.appendChild(host);
    card.addEventListener('click', () => { reachedCard = true; });
    host.addEventListener('click', (e) => component.stopAtCard(e));

    host.dispatchEvent(event);

    expect(reachedCard).toBe(false);
  });
});
