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

import type { ApiV3Service } from 'core-app/core/apiv3/api-v3.service';
import type { ConfigurationService } from 'core-app/core/config/configuration.service';
import type { TurboRequestsService } from 'core-app/core/turbo/turbo-requests.service';
import { useAngularServices, type PickedServices, type ServiceKey } from 'core-stimulus/mixins/use-angular-services';
import { TurboRequestError } from 'core-turbo/turbo-request-error';
import type AutoScrollingController from './auto-scrolling.controller';
import BaseController from './base.controller';

export default class PollingController extends BaseController {
  static services:ServiceKey[] = ['turboRequests', 'apiV3Service', 'configurationService'];

  static outlets = ['work-packages--activities-tab--auto-scrolling'];
  declare readonly workPackagesActivitiesTabAutoScrollingOutlet:AutoScrollingController;
  private get autoScrollingOutlet() { return this.workPackagesActivitiesTabAutoScrollingOutlet; }

  static values = {
    lastServerTimestamp: String,
    pollingIntervalInMs: { type: Number, default: 10000 },
    showConflictFlashMessageUrl: String,
    updateStreamsPath: String,
  };

  declare lastServerTimestampValue:string;
  declare pollingIntervalInMsValue:number;
  declare showConflictFlashMessageUrlValue:string;
  declare updateStreamsPathValue:string;

  static targets = ['editForm', 'reactionButton'];
  declare readonly editFormTargets:HTMLFormElement[];
  declare readonly reactionButtonTargets:HTMLElement[];

  declare turboRequests:TurboRequestsService;
  declare apiV3Service:ApiV3Service;
  declare configurationService:ConfigurationService;
  declare services:Promise<PickedServices<'turboRequests'|'apiV3Service'|'configurationService'>>;

  // A poll failing with one of these statuses can only repeat the same failure
  // (the session or the work package's visibility is gone), so polling halts
  // until the next page load instead of retrying forever.
  private static readonly permanentFailureStatuses = [401, 403, 404];

  private updateInProgress = false;
  private pollingHalted = false;
  private intervalId:number;
  private abortController = new AbortController();
  private refreshWhenIdleId:number|null = null;

  initialize() {
    super.initialize();
    useAngularServices(this);
  }

  servicesConnected() {
    this.setupEventListeners();
    this.safeUpdateWorkPackageFormsWithStateChecks();
    this.setLatestKnownChangesetUpdatedAt();
    this.startPolling();
  }

  disconnect() {
    this.removeEventListeners();
    this.stopPolling();
    this.stopRefreshWhenIdle();
  }

  handleWorkPackageUpdate(_event?:Event):void {
    // wait statically as the events triggering this, fire when an async request was started, not ended
    // I don't see a way to detect the end of the async requests reliably, thus the static wait
    setTimeout(() => this.updateActivitiesList(), 2000);
  }

  async updateActivitiesList() {
    if (this.updateInProgress || this.pollingHalted) return;

    this.updateInProgress = true;
    const editingJournals = this.captureEditingJournals();
    // Unfocus any reaction buttons that may have been focused
    // otherwise the browser will perform an auto scroll to the before focused button after the stream update was applied
    this.unfocusReactionButtons();

    // Capture scroll position before the update
    const journalsContainerAtBottom = this.autoScrollingOutlet.isJournalsContainerScrolledToBottom();

    void this.performUpdateStreamsRequest(this.prepareUpdateStreamsUrl(editingJournals))
      .then(({ html, headers }) => {
        this.handleUpdateStreamsResponse(html, headers, journalsContainerAtBottom);
      }).catch((error) => {
        if (this.isPermanentPollingFailure(error)) {
          this.haltPolling();
        } else {
          console.error('Error updating activities list:', error);
        }
      }).finally(() => {
        this.updateInProgress = false;
      });
  }

  setLastServerTimestampViaHeaders(headers:Headers) {
    if (headers.has('X-Server-Timestamp')) {
      this.lastServerTimestampValue = headers.get('X-Server-Timestamp')!;
    }
  }

  private startPolling() {
    if (this.pollingHalted) return;

    if (this.intervalId) {
      this.stopPolling();
    }

    this.intervalId = window.setInterval(() => this.updateActivitiesList(), this.pollingIntervalInMsValue);
  }

  private stopPolling() {
    window.clearInterval(this.intervalId);
  }

  private isPermanentPollingFailure(error:unknown):boolean {
    return error instanceof TurboRequestError
      && PollingController.permanentFailureStatuses.includes(error.status);
  }

  private haltPolling() {
    this.pollingHalted = true;
    this.stopPolling();
  }

  private setLatestKnownChangesetUpdatedAt() {
    const latestChangesetUpdatedAt = this.parseLatestChangesetUpdatedAtFromDom();

    if (latestChangesetUpdatedAt) {
      localStorage.setItem(this.latestKnownChangesetUpdatedAtKey, latestChangesetUpdatedAt.toString());
    }
  }

  private getLatestKnownChangesetUpdatedAt():Date | null {
    const latestKnownChangesetUpdatedAt = localStorage.getItem(this.latestKnownChangesetUpdatedAtKey);
    return latestKnownChangesetUpdatedAt ? new Date(latestKnownChangesetUpdatedAt) : null;
  }

  private get latestKnownChangesetUpdatedAtKey():string {
    return `work-package-${this.indexOutlet.workPackageIdValue}-latest-known-changeset-updated-at-${this.indexOutlet.userIdValue}`;
  }

  private setupEventListeners() {
    const { signal } = this.abortController;

    const handlers = {
      workPackageUpdated: () => { void this.handleWorkPackageUpdate(); },
      workPackageNotificationsUpdated: () => { void this.handleWorkPackageUpdate(); },
      visibilityChange: () => { void this.handleVisibilityChange(); },
    };

    document.addEventListener('work-package-updated', handlers.workPackageUpdated, { signal });
    document.addEventListener('work-package-notifications-updated', handlers.workPackageNotificationsUpdated, { signal });
    document.addEventListener('visibilitychange', handlers.visibilityChange, { signal });
  }

  private removeEventListeners() {
    this.abortController.abort();
  }

  private handleVisibilityChange() {
    if (document.hidden) {
      this.stopPolling();
    } else {
      void this.updateActivitiesList();
      this.startPolling();
    }
  }

  private unfocusReactionButtons() {
    this.reactionButtonTargets.forEach((button) => button.blur());
  }

  private performUpdateStreamsRequest(url:string):Promise<{ html:string, headers:Headers }> {
    return this.turboRequests.request(url, {
      method: 'GET',
      headers: { 'X-CSRF-Token': this.csrfToken },
    }, true); // suppress error toast in polling to avoid spamming the user when having e.g. network issues
  }

  private prepareUpdateStreamsUrl(editingJournals:Set<string>):string {
    const baseUrl = window.location.origin;
    const url = new URL(this.updateStreamsPathValue, baseUrl);

    url.searchParams.set('sortBy', this.indexOutlet.sortingValue);
    url.searchParams.set('filter', this.indexOutlet.filterValue);
    url.searchParams.set('last_update_timestamp', this.lastServerTimestampValue);

    if (editingJournals.size > 0) {
      url.searchParams.set('editing_journals', Array.from(editingJournals).join(','));
    }

    return url.toString();
  }

  private handleUpdateStreamsResponse(html:string, headers:Headers, journalsContainerAtBottom:boolean) {
    // the timeout is required in order to give the Turbo.renderStream method enough time to render the new journals
    // the methods below partially rely on the DOM to be updated
    // a specific signal would be way better than a static timeout, but I couldn't find a suitable one
    setTimeout(() => {
      this.setLastServerTimestampViaHeaders(headers);
      this.checkForAndHandleWorkPackageUpdate(html);
      this.checkForNewNotifications(html);
      this.performAutoScrolling(html, journalsContainerAtBottom);
      this.setLatestKnownChangesetUpdatedAt();
    }, 100);
  }

  private checkForAndHandleWorkPackageUpdate(html:string) {
    if (html.includes('work-packages-activities-tab-journals-item-component-details--journal-detail-container')) {
      if (this.latestChangesetFromOtherUser()) {
        this.safeUpdateWorkPackageForms();
      }
    }
  }

  private safeUpdateWorkPackageFormsWithStateChecks() {
    const latestKnownChangesetIsOutdated = this.latestKnownChangesetOutdated();
    const latestChangesetIsFromOtherUser = this.latestChangesetFromOtherUser();

    if (latestKnownChangesetIsOutdated && latestChangesetIsFromOtherUser) {
      this.safeUpdateWorkPackageForms();
    }
  }

  private safeUpdateWorkPackageForms() {
    if (this.anyInlineEditActiveInWpSingleView()) {
      // With concurrent edits merged, the open edit is saved unless it touches what the other
      // user changed (the save reports that conflict), so refresh once editing ends instead.
      if (this.concurrentEditMergeEnabled()) {
        this.refreshWhenIdle();
        return;
      }
      this.showConflictFlashMessage();
    } else {
      this.updateWorkPackageForms();
    }
  }

  private checkForNewNotifications(html:string) {
    if (html.includes('data-op-ian-center-update-immediate')) {
      this.updateNotificationCenter();
    }
  }

  private latestKnownChangesetOutdated():boolean {
    const latestKnownChangesetUpdatedAt = this.getLatestKnownChangesetUpdatedAt();
    const latestChangesetUpdatedAt = this.parseLatestChangesetUpdatedAtFromDom();

    return !!(latestKnownChangesetUpdatedAt && latestChangesetUpdatedAt && (latestKnownChangesetUpdatedAt < latestChangesetUpdatedAt));
  }

  private latestChangesetFromOtherUser():boolean {
    const latestChangesetUserId = this.parseLatestChangesetUserIdFromDom();

    return !!(latestChangesetUserId && (latestChangesetUserId !== this.indexOutlet.userIdValue));
  }

  private anyInlineEditActiveInWpSingleView():boolean {
    const wpSingleViewElement = document.querySelector('wp-single-view');
    if (wpSingleViewElement) {
      return wpSingleViewElement.querySelector('.inline-edit--active-field') !== null;
    }
    return false;
  }

  private concurrentEditMergeEnabled():boolean {
    return this.configurationService.activeFeatureFlags.includes('workPackageConcurrentEditMerge');
  }

  private refreshWhenIdle() {
    if (this.refreshWhenIdleId !== null) return;

    this.refreshWhenIdleId = window.setInterval(() => {
      if (!this.anyInlineEditActiveInWpSingleView()) {
        this.stopRefreshWhenIdle();
        this.updateWorkPackageForms();
      }
    }, 2000);
  }

  private stopRefreshWhenIdle() {
    if (this.refreshWhenIdleId !== null) {
      window.clearInterval(this.refreshWhenIdleId);
      this.refreshWhenIdleId = null;
    }
  }

  private showConflictFlashMessage() {
    // currently we do not have a programmatic way to show the primer flash messages
    // so we just do a request to the server to show it
    // should be refactored once we have a programmatic way to show the primer flash messages!
    const url = `${this.showConflictFlashMessageUrlValue}?scheme=warning`;
    void this.turboRequests.request(url, { method: 'GET' });
  }

  private updateWorkPackageForms() {
    const wp = this.apiV3Service.work_packages.id(this.indexOutlet.workPackageIdValue);
    void wp.refresh();
  }

  private updateNotificationCenter() {
    document.dispatchEvent(new Event('ian-update-immediate'));
  }

  private parseLatestChangesetUserIdFromDom():number | null {
    const latestChangesetUpdatedAt = this.parseLatestChangesetUpdatedAtFromDom();
    if (!latestChangesetUpdatedAt) return null;

    const railsTimestamp = latestChangesetUpdatedAt.getTime() / 1000;
    const element = (this.element)
      .querySelector(`[data-journal-with-changeset-updated-at="${railsTimestamp}"]`);

    if (!element) return null;

    const userId = element.getAttribute('data-journal-with-changeset-user-id');

    return userId ? parseInt(userId, 10) : null;
  }

  private parseLatestChangesetUpdatedAtFromDom():Date | null {
    const elements = (this.element).querySelectorAll('[data-journal-with-changeset-updated-at]');

    const dates = Array.from(elements)
      .map((element) => element.getAttribute('data-journal-with-changeset-updated-at'))
      .filter((dateStr):dateStr is string => dateStr !== null)
      .map((dateStr) => new Date(parseInt(dateStr, 10) * 1000))
      .filter((date) => !Number.isNaN(date.getTime())); // filter out invalid dates

    if (dates.length === 0) return null;

    // find the latest date
    return new Date(Math.max(...dates.map((date) => date.getTime())));
  }

  private captureEditingJournals():Set<string> {
    const editingJournals = new Set<string>();

    const editForms = this.editFormTargets;
    editForms.forEach((form) => {
      const journalId = form.dataset.journalId;
      if (journalId) { editingJournals.add(journalId); }
    });

    return editingJournals;
  }

  private performAutoScrolling(html:string, journalsContainerAtBottom:boolean) {
    // only process append, prepend and update actions
    if (!(html.includes('action="append"') || html.includes('action="prepend"') || html.includes('action="update"'))) {
      return;
    }

    this.autoScrollingOutlet.performAutoScrollingOnStreamsUpdate(journalsContainerAtBottom);
  }
}
