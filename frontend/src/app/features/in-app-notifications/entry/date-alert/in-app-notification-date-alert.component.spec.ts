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

import { TestBed } from '@angular/core/testing';
import moment from 'moment';
import { I18nService } from 'core-app/core/i18n/i18n.service';
import { TimezoneService } from 'core-app/core/datetime/timezone.service';
import { INotification } from 'core-app/core/state/in-app-notifications/in-app-notification.model';
import { InAppNotificationDateAlertComponent } from './in-app-notification-date-alert.component';

describe('InAppNotificationDateAlertComponent', () => {
  const link = { href: '/api/v3/work_packages/42', title: 'Work package' };

  function dueDateAlert(dueDate:string):INotification {
    const detailLink = { href: '/api/v3/notifications/1/details/0', title: 'Detail' };
    return {
      id: 'notification-1', subject: 'Work package', createdAt: '2026-10-29T10:00:00Z', updatedAt: '2026-10-29T10:00:00Z',
      reason: 'dateAlert', readIAN: false, readEmail: null, expanded: false,
      _links: { self: link, actor: link, project: { href: '/api/v3/projects/7', title: 'Project' }, resource: link, activity: link },
      _embedded: { details: [{ property: 'dueDate', value: dueDate, _links: { self: detailLink, schema: detailLink } }] },
    };
  }

  function render(workPackageClosed:boolean) {
    TestBed.configureTestingModule({
      declarations: [InAppNotificationDateAlertComponent],
      providers: [
        { provide: I18nService, useValue: { t: (key:string) => key } },
        { provide: TimezoneService, useValue: { parseISODate: (date:string) => moment(date) } },
      ],
    });

    const fixture = TestBed.createComponent(InAppNotificationDateAlertComponent);
    const threeDaysAgo = moment().subtract(3, 'days').format('YYYY-MM-DD');
    fixture.componentRef.setInput('aggregatedNotifications', [dueDateAlert(threeDaysAgo)]);
    fixture.componentRef.setInput('workPackageClosed', workPackageClosed);
    fixture.detectChanges();

    return fixture.nativeElement as HTMLElement;
  }

  it('shows a past finish date of an open work package as overdue', () => {
    const host = render(false);

    expect(host).toHaveClass('op-ian-date-alert_overdue');
    expect(host).toHaveTextContent('js.notifications.date_alerts.overdue');
    expect(host).toHaveTextContent('js.notifications.date_alerts.overdue_since');
  });

  it('does not show a past finish date of a closed work package as overdue', () => {
    const host = render(true);

    expect(host).not.toHaveClass('op-ian-date-alert_overdue');
    expect(host).toHaveTextContent('js.work_packages.properties.dueDate');
    expect(host).toHaveTextContent('js.notifications.date_alerts.property_was');
    expect(host).not.toHaveTextContent('js.notifications.date_alerts.overdue');
  });
});
