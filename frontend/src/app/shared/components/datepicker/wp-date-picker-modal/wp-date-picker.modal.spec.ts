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

import { OpWpDatePickerModalComponent } from './wp-date-picker.modal';

describe('OpWpDatePickerModalComponent', () => {
  function frameParams(resource:Record<string, unknown>) {
    const modal = Object.create(OpWpDatePickerModalComponent.prototype) as OpWpDatePickerModalComponent;
    Object.assign(modal, {
      resource,
      pathHelper: { workPackageDatepickerDialogContentPath: (id:string) => `/work_packages/${id}/date_picker/dialog` },
      locals: { name: 'dueDate' },
    });
    modal.updateFrameSrc();
    return new URL(modal.turboFrameSrc).searchParams;
  }

  it.each([true, false])('passes ignoreNonWorkingDays=%s from the work package resource to the dialog', (value) => {
    const params = frameParams({ id: 'new', startDate: '2026-10-25', dueDate: '2026-11-05', duration: 'P12D', ignoreNonWorkingDays: value });

    expect(params.get('work_package[ignore_non_working_days]')).toBe(String(value));
    expect(params.get('work_package[initial][ignore_non_working_days]')).toBe(String(value));
  });
});
