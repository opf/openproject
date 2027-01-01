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

import { CommonModule } from '@angular/common';
import { TestBed } from '@angular/core/testing';
import { BehaviorSubject, ReplaySubject } from 'rxjs';
import { fireEvent, waitFor, within } from '@testing-library/dom';
import { server, userEvent } from 'vitest/browser';
import { I18nService } from 'core-app/core/i18n/i18n.service';
import { ApiV3Service } from 'core-app/core/apiv3/api-v3.service';
import { TimezoneService } from 'core-app/core/datetime/timezone.service';
import { PathHelperService } from 'core-app/core/path-helper/path-helper.service';
import { DeviceService } from 'core-app/core/browser/device.service';
import { UrlParamsService } from 'core-app/core/navigation/url-params.service';
import { ColorsService } from 'core-app/shared/components/colors/colors.service';
import { PrimerCounterComponent } from 'core-app/shared/components/primer/counter.component';
import { ContentLoaderModule } from '@ngneat/content-loader';
import { provideHttpClient } from '@angular/common/http';
import { provideHttpClientTesting } from '@angular/common/http/testing';
import { OpContentLoaderComponent } from 'core-app/shared/components/op-content-loader/op-content-loader.component';
import { HalResourceService } from 'core-app/features/hal/services/hal-resource.service';
import { WorkPackageResource } from 'core-app/features/hal/resources/work-package-resource';
import { INotification } from 'core-app/core/state/in-app-notifications/in-app-notification.model';
import { IanCenterService } from './center/state/ian-center.service';
import { IanBellService } from './bell/state/ian-bell.service';
import { InAppNotificationCenterComponent } from './center/in-app-notification-center.component';
import { InAppNotificationEntryComponent } from './entry/in-app-notification-entry.component';
import { InAppNotificationStatusComponent } from './entry/status/in-app-notification-status.component';
import { InAppNotificationActorsLineComponent } from './entry/actors-line/in-app-notification-actors-line.component';
import { InAppNotificationRelativeTimeComponent } from './entry/relative-time/in-app-notification-relative-time.component';
import { InAppNotificationDateAlertComponent } from './entry/date-alert/in-app-notification-date-alert.component';
import { OpTooltipDirective } from 'core-app/shared/components/primer/tooltip.directive';
import { InAppNotificationReminderAlertComponent } from './entry/reminder-alert/in-app-notification-reminder-alert.component';
import { NoResultsActionDirective, NoResultsComponent } from 'core-app/shared/components/blankslate/no-results.component';

describe('Notification template contracts', () => {
  const link = { href: '/api/v3/work_packages/42', title: 'Work package' };
  const notification:INotification = {
    id: 'notification-7', subject: 'Work package', createdAt: '2026-10-29T10:00:00Z', updatedAt: '2026-10-29T10:00:00Z',
    reason: 'mentioned', readIAN: false, readEmail: null, expanded: false,
    _links: { self: link, actor: link, project: { href: '/api/v3/projects/7', title: 'Project' }, resource: link, activity: link },
    _embedded: { details: [] },
  };

  function setup(params:Record<string, string> = {}, messages:Record<string, string> = {}) {
    const count = new ReplaySubject<number>(1);
    const loading = new ReplaySubject<boolean>(1);
    const notifications = new ReplaySubject<INotification[][]>(1);
    const selected = new BehaviorSubject<string|null>(null);
    const workPackage = new ReplaySubject<WorkPackageResource>(1);
    const markAsRead = vi.fn();
    const openSplitScreen = vi.fn();
    const cached = { displayId: 'DEMO-42' };
    TestBed.configureTestingModule({
      imports: [CommonModule, PrimerCounterComponent, ContentLoaderModule, OpTooltipDirective,
        NoResultsComponent, NoResultsActionDirective],
      declarations: [OpContentLoaderComponent, InAppNotificationCenterComponent, InAppNotificationEntryComponent, InAppNotificationStatusComponent,
        InAppNotificationActorsLineComponent, InAppNotificationRelativeTimeComponent, InAppNotificationDateAlertComponent, InAppNotificationReminderAlertComponent],
      providers: [
        provideHttpClient(), provideHttpClientTesting(),
        { provide: I18nService, useValue: { t: (key:string, options?:{ url?:string }) => (
          key === 'js.notifications.settings.change_notification_settings'
            ? `<a target="_blank" href="${options?.url}">Change notification settings</a>`
            : messages[key] ?? key
        ), locale: 'en' } },
        { provide: TimezoneService, useValue: {
          formattedDatetime: () => '12:30',
          formattedRelativeDateTime: () => 'a minute ago',
        } },
        { provide: PathHelperService, useValue: {
          myNotificationsSettingsPath: () => '/my/notifications', projectPath: (id:string) => `/projects/${id}`,
          workPackagePath: (id:string) => `/work_packages/${id}`,
        } },
        { provide: DeviceService, useValue: { isMobile: false } },
        { provide: UrlParamsService, useValue: { get: (key:string) => params[key] ?? null } },
        { provide: ColorsService, useValue: { colorMode: () => 'light' } },
        { provide: ApiV3Service, useValue: { work_packages: {
          id: () => ({ requireAndStream: () => workPackage }), cache: { current: () => cached },
        } } },
        { provide: IanBellService, useValue: { unread$: count } },
        { provide: IanCenterService, useValue: {
          loading$: loading, notifications$: notifications,
          selectedWorkPackage$: selected, hasMoreThanPageSize$: new BehaviorSubject(false), notLoaded$: new BehaviorSubject(0),
          query: { selectLoading: () => loading }, setFacet: vi.fn(), setFilters: vi.fn(), markAsRead, openSplitScreen,
        } },
      ],
    });
    for (const component of [InAppNotificationActorsLineComponent, InAppNotificationDateAlertComponent,
      InAppNotificationReminderAlertComponent]) {
      TestBed.overrideComponent(component, { set: { template: '' } });
    }
    return { count, loading, notifications, selected, workPackage, markAsRead, openSplitScreen };
  }

  it('keeps unresolved and empty counts distinct while loading and filtering', () => {
    const { count, loading, notifications, markAsRead } = setup();
    const fixture = TestBed.createComponent(InAppNotificationCenterComponent);
    const host = fixture.nativeElement as HTMLElement;

    fixture.detectChanges();

    expect(host.querySelector('[data-test-selector="op-ian-center--loading-indicator"]')).toBeInTheDocument();

    loading.next(false);
    notifications.next([]);
    fixture.detectChanges();

    expect(host).toHaveTextContent('js.notifications.center.empty_state.no_notification');
    expect(host).not.toHaveTextContent('js.notifications.center.no_results.at_all');
    expect(host).not.toHaveTextContent('js.notifications.center.no_results.with_current_filter');

    count.next(3);
    fixture.detectChanges();

    expect(host).toHaveTextContent('js.notifications.center.empty_state.no_notification_for_filter');
    expect(host).toHaveTextContent('js.notifications.center.no_results.with_current_filter');

    count.next(0);
    fixture.detectChanges();

    expect(host).toHaveTextContent('js.notifications.center.no_results.at_all');
    expect(within(host).getByRole('link', { name: 'Change notification settings' })).toBeVisible();

    count.next(3);
    fixture.detectChanges();

    expect(within(host).queryByRole('link', { name: 'Change notification settings' })).not.toBeInTheDocument();
    expect(within(host).getByRole('heading', {
      level: 3, name: 'js.notifications.center.empty_state.no_notification_for_filter',
    })).toBeVisible();
    expect(markAsRead).not.toHaveBeenCalled();
  });

  it('preserves first-group selection by numeric and display identifiers without read side effects', () => {
    const { notifications, selected, markAsRead } = setup();
    const fixture = TestBed.createComponent(InAppNotificationCenterComponent);
    const isSelected = fixture.componentInstance.firstNotificationIsSelected;

    notifications.next([]);
    expect(isSelected()).toBe(false);
    selected.next('42');
    expect(isSelected()).toBe(false);
    notifications.next([[notification]]);
    expect(isSelected()).toBe(true);
    selected.next('DEMO-42');
    expect(isSelected()).toBe(true);
    selected.next('43');
    expect(isSelected()).toBe(false);
    expect(markAsRead).not.toHaveBeenCalled();
  });

  it('keeps the empty-state status mounted across loading and repeated results without moving focus', () => {
    const { count, loading, notifications, markAsRead } = setup();
    const fixture = TestBed.createComponent(InAppNotificationCenterComponent);
    const host = fixture.nativeElement as HTMLElement;
    fixture.detectChanges();
    const status = within(host).getByRole('status');
    const filterButton = document.createElement('button');
    filterButton.textContent = 'Filter notifications';
    host.append(filterButton);
    filterButton.focus();

    expect(status).toHaveAttribute('aria-live', 'polite');
    expect(status).toBeEmptyDOMElement();
    count.next(3);

    for (let cycle = 0; cycle < 2; cycle += 1) {
      loading.next(false);
      notifications.next([]);
      fixture.detectChanges();

      expect(within(host).getByRole('status')).toBe(status);
      expect(status).toHaveTextContent('js.notifications.center.empty_state.no_notification_for_filter');
      expect(filterButton).toHaveFocus();

      loading.next(true);
      fixture.detectChanges();

      expect(within(host).getByRole('status')).toBe(status);
      expect(status).toBeEmptyDOMElement();

      notifications.next([[notification]]);
      loading.next(false);
      fixture.detectChanges();

      expect(within(host).getByRole('status')).toBe(status);
      expect(status).toBeEmptyDOMElement();
      expect(filterButton).toHaveFocus();
    }

    expect(markAsRead).not.toHaveBeenCalled();
  });

  it('renders relative time on the first pass and keeps it up to date', () => {
    setup();
    const fixture = TestBed.createComponent(InAppNotificationRelativeTimeComponent);
    fixture.componentRef.setInput('notification', notification);
    fixture.componentRef.setInput('hasActorByLine', false);
    const time = vi.spyOn(TestBed.inject(TimezoneService), 'formattedRelativeDateTime');
    vi.useFakeTimers({ toFake: ['setInterval', 'clearInterval'] });
    try {
      fixture.detectChanges();
      expect(fixture.nativeElement).toHaveTextContent('a minute ago.');
      time.mockReturnValue('two minutes ago');
      vi.advanceTimersByTime(10000);
      fixture.detectChanges();
      expect(fixture.nativeElement).toHaveTextContent('two minutes ago.');
    } finally {
      fixture.destroy();
      vi.useRealTimers();
    }
  });

  async function renderScrollableCenter(height = 400) {
    const state = setup();
    const fixture = TestBed.createComponent(InAppNotificationCenterComponent);
    const host = fixture.nativeElement as HTMLElement;
    host.style.height = `${height}px`;
    const groups = Array.from({ length: 100 }, (_, id) => [{
      ...notification, id, _links: { ...notification._links, resource: { ...link, href: `/api/v3/work_packages/${id + 1}` } },
    }]);
    state.notifications.next(groups);
    state.loading.next(false);
    fixture.detectChanges();

    const viewport = host.querySelector<HTMLElement>('.op-ian-center--viewport')!;
    const item = (id:number) => host.querySelector(`[data-test-selector="op-ian-notification-item-${id}"]`);
    await waitFor(() => expect(item(0)).toBeInTheDocument());
    const mounted = () => Array.from(viewport.querySelectorAll('.op-ian-item'));
    const scroll = async (offset:number) => {
      viewport.scrollTop = offset;
      await new Promise<void>((resolve) => requestAnimationFrame(() => requestAnimationFrame(() => resolve())));
    };
    return { ...state, fixture, viewport, groups, item, mounted, scroll };
  }

  async function scrollToLastGroup() {
    const state = await renderScrollableCenter();
    state.viewport.scrollTop = state.viewport.scrollHeight;
    await waitFor(() => expect(state.item(99)).toBeInTheDocument());
    return state;
  }

  it('refills two buffer rows only when scrolling reaches the edge of the rendered range', async () => {
    const { mounted, scroll } = await renderScrollableCenter();
    const initial = mounted();
    expect(initial).toHaveLength(6);
    await scroll(100);
    expect(mounted()).toEqual(initial);
    await scroll(200);
    const next = mounted();
    expect(next).toHaveLength(7);
    expect(next[0]).toBe(initial[1]);
    await scroll(300);
    expect(mounted()).toEqual(next);
    await scroll(100);
    expect(mounted()).toHaveLength(6);
    expect(mounted()[1]).toBe(initial[1]);
  });

  it('keeps the buffer when a partially visible row leaves the viewport', async () => {
    const { mounted, scroll } = await renderScrollableCenter(350);
    await scroll(360);
    const rows = mounted();
    expect(rows).toHaveLength(8);
    await scroll(400);
    expect(mounted()).toEqual(rows);
    await scroll(500);
    expect(mounted()).toEqual(rows);
    await scroll(499);
    expect(mounted()).toEqual(rows);
  });

  it('windows notification groups and updates the visible entries after the last group is removed', async () => {
    const { fixture, viewport, notifications, groups, item, markAsRead } = await scrollToLastGroup();
    expect(viewport.scrollHeight).toBe(10000);
    expect(item(0)).toBeNull();
    expect(viewport.querySelectorAll('.op-ian-item').length).toBeLessThan(20);
    expect(item(99)!.getBoundingClientRect().bottom).toBeCloseTo(viewport.getBoundingClientRect().bottom, 0);

    notifications.next(groups.slice(0, -1));
    fixture.detectChanges();
    await waitFor(() => expect(item(99)).toBeNull());
    expect(item(98)).toBeInTheDocument();

    viewport.scrollTop = 0;
    await waitFor(() => expect(item(0)).toBeInTheDocument());
    expect(item(98)).toBeNull();
    expect(markAsRead).not.toHaveBeenCalled();
  });

  it('shows the first groups and current selection after replacing a scrolled list with equally many groups', async () => {
    const { fixture, viewport, loading, notifications, selected, groups, item } = await scrollToLastGroup();
    loading.next(true);
    fixture.detectChanges();
    expect(viewport).not.toBeInTheDocument();

    notifications.next(groups.map(([record]) => [{ ...record, id: record.id + 100 }]));
    selected.next('2');
    loading.next(false);
    fixture.detectChanges();

    await waitFor(() => expect(item(100)).toBeInTheDocument());
    expect(item(100)).not.toHaveClass('op-ian-item_selected');
    expect(item(101)).toHaveClass('op-ian-item_selected');
    expect(item(99)).toBeNull();
    expect(item(199)).toBeNull();
  });

  it('exposes the project-filter empty-state message as a status', () => {
    const { count, loading, notifications } = setup({ filter: 'project', name: '7' });
    const fixture = TestBed.createComponent(InAppNotificationCenterComponent);
    count.next(3);
    loading.next(false);
    notifications.next([]);
    fixture.detectChanges();

    const status = within(fixture.nativeElement as HTMLElement).getByRole('status');
    expect(within(status).getByRole('heading', {
      level: 3, name: 'js.notifications.center.empty_state.no_notification_with_current_project_filter',
    })).toHaveClass('blankslate-heading');
    expect(status).toHaveTextContent('js.notifications.center.no_results.with_current_filter');
    expect(status.querySelector('img')).toHaveAttribute('alt', '');
    expect(within(status).queryByRole('link')).not.toBeInTheDocument();
  });

  it('preserves keyboard access to notification settings when there are no notifications', async () => {
    const { count, loading, notifications } = setup();
    const fixture = TestBed.createComponent(InAppNotificationCenterComponent);
    count.next(0);
    loading.next(false);
    notifications.next([]);
    fixture.detectChanges();

    const status = within(fixture.nativeElement as HTMLElement).getByRole('status');
    const link = within(status).getByRole('link', { name: 'Change notification settings' });
    expect(link).toHaveAttribute('href', '/my/notifications');
    expect(link).toHaveAttribute('target', '_blank');
    expect(status).toHaveTextContent('js.notifications.center.no_results.at_all');
    expect(within(status).getByRole('heading', {
      level: 3, name: 'js.notifications.center.empty_state.no_notification',
    })).toHaveClass('blankslate-heading');
    expect(link.closest('.blankslate-action')).not.toBeNull();

    const filterButton = document.createElement('button');
    filterButton.textContent = 'Filter notifications';
    (fixture.nativeElement as HTMLElement).prepend(filterButton);
    filterButton.focus();
    if (server.browser === 'webkit') {
      await userEvent.keyboard('{Alt>}{Tab}{/Alt}');
    } else {
      await userEvent.tab();
    }

    expect(link).toHaveFocus();
  });

  it.each([1200, 390])('keeps the empty-state content readable and contained at %ipx', async (width) => {
    const { count, loading, notifications } = setup({}, {
      'js.notifications.center.empty_state.no_notification': 'Looks like you are all caught up.',
      'js.notifications.center.no_results.at_all': 'New notifications will appear here when there is activity that concerns you.',
    });
    const fixture = TestBed.createComponent(InAppNotificationCenterComponent);
    const host = fixture.nativeElement as HTMLElement;
    host.style.width = `${width}px`;
    host.style.height = '600px';
    count.next(0);
    loading.next(false);
    notifications.next([]);
    fixture.detectChanges();
    await fixture.whenStable();

    const view = within(host);
    const status = view.getByRole('status');
    const heading = view.getByRole('heading', { name: 'Looks like you are all caught up.' });
    const content = host.querySelector('.op-ian-center--content')!;
    const blankslate = status.querySelector('op-no-results')!;
    const contentRect = content.getBoundingClientRect();
    const statusRect = status.getBoundingClientRect();
    const blankslateRect = blankslate.getBoundingClientRect();
    const headingRect = heading.getBoundingClientRect();

    expect(statusRect.width).toBeGreaterThan(contentRect.width / 2);
    expect(statusRect.width).toBeLessThanOrEqual(contentRect.width);
    expect(blankslateRect.width).toBeCloseTo(statusRect.width);
    expect(headingRect.height).toBeLessThan(100);
    expect(statusRect.top).toBeGreaterThanOrEqual(contentRect.top);
    expect(statusRect.bottom).toBeLessThanOrEqual(contentRect.bottom);
  });

  function renderEntry() {
    const state = setup();
    const fixture = TestBed.createComponent(InAppNotificationEntryComponent);
    fixture.componentRef.setInput('notification', notification);
    fixture.componentRef.setInput('aggregatedNotifications', [notification, { ...notification, id: 'notification-8' }]);
    fixture.detectChanges();
    const view = within(fixture.nativeElement as HTMLElement);
    return { ...state, fixture, view };
  }

  function loadWorkPackage({ fixture, workPackage }:ReturnType<typeof renderEntry>):void {
    const factory = TestBed.inject(HalResourceService);
    factory.registerResource('WorkPackage', { cls: WorkPackageResource });
    workPackage.next(factory.createHalResourceOfType<WorkPackageResource>('WorkPackage', {
      id: '42', displayId: 'DEMO-42', subject: 'Work package',
      _links: { self: link, status: { href: '/api/v3/statuses/1', title: 'Open' }, type: { href: '/api/v3/types/2', title: 'Task' } },
    }, true));
    fixture.detectChanges();
  }

  function entry() {
    const state = renderEntry();
    loadWorkPackage(state);
    return state;
  }

  const markAsReadName = 'js.notifications.center.mark_as_read';

  it.each([
    { activation: 'ctrl-click', fire: (button:HTMLElement) => fireEvent.click(button, { ctrlKey: true }), prevented: false },
    { activation: 'Enter', fire: (button:HTMLElement) => fireEvent.keyDown(button, { key: 'Enter' }), prevented: true },
    { activation: 'Space', fire: (button:HTMLElement) => fireEvent.keyDown(button, { key: ' ' }), prevented: true },
  ])('marks only the aggregated records on $activation without opening details', ({ fire, prevented }) => {
    const { fixture, view, markAsRead, openSplitScreen } = entry();
    const clicked = vi.spyOn(fixture.componentInstance, 'onClick');

    const notPrevented = fire(view.getByRole('button', { name: markAsReadName }));

    expect(markAsRead).toHaveBeenCalledExactlyOnceWith(['notification-7', 'notification-8']);
    expect(clicked).not.toHaveBeenCalled();
    expect(openSplitScreen).not.toHaveBeenCalled();
    expect(notPrevented).toBe(!prevented);
  });

  it.each(['ctrlKey', 'shiftKey', 'metaKey'])('preserves the existing %s keyboard binding filter', (modifier) => {
    const { fixture, view, markAsRead, openSplitScreen } = entry();
    const clicked = vi.spyOn(fixture.componentInstance, 'onClick');

    const notPrevented = fireEvent.keyDown(view.getByRole('button', { name: markAsReadName }), { key: 'Enter', [modifier]: true });

    expect(markAsRead).not.toHaveBeenCalled();
    expect(clicked).not.toHaveBeenCalled();
    expect(openSplitScreen).not.toHaveBeenCalled();
    expect(notPrevented).toBe(true);
  });

  it.each(['Enter', ' '])('opens the selected work-package details on %s without marking records read', async (key) => {
    const { fixture, openSplitScreen, markAsRead } = entry();
    const row = (fixture.nativeElement as HTMLElement).querySelector<HTMLElement>('.op-ian-item--row')!;

    const notPrevented = fireEvent.keyDown(row, { key });

    await waitFor(() => expect(openSplitScreen).toHaveBeenCalledExactlyOnceWith('DEMO-42', 'activity'));
    expect(notPrevented).toBe(false);
    expect(markAsRead).not.toHaveBeenCalled();
  });

  it('shows mark-as-read actions for a loaded unread record and hides them once read', () => {
    const state = renderEntry();
    const { fixture, view, markAsRead } = state;

    expect(view.queryByRole('button', { name: markAsReadName })).not.toBeInTheDocument();

    loadWorkPackage(state);

    expect(view.getByRole('button', { name: markAsReadName })).toBeInTheDocument();

    fixture.componentRef.setInput('notification', { ...notification, readIAN: true });
    fixture.detectChanges();

    expect(view.queryByRole('button', { name: markAsReadName })).not.toBeInTheDocument();
    expect(markAsRead).not.toHaveBeenCalled();
  });

  it.each(['DEMO-42', 'Project'])('keeps the native %s link from selecting the notification', (name) => {
    const { fixture, view, markAsRead } = entry();
    const clicked = vi.spyOn(fixture.componentInstance, 'onClick');
    const anchor = view.getByRole('link', { name });
    let preventedByHandler = true;
    anchor.addEventListener('click', (activation) => {
      preventedByHandler = activation.defaultPrevented;
      activation.preventDefault();
    }, { once: true });

    fireEvent.click(anchor, { ctrlKey: true });

    expect(preventedByHandler).toBe(false);
    expect(clicked).not.toHaveBeenCalled();
    expect(markAsRead).not.toHaveBeenCalled();
  });
});
