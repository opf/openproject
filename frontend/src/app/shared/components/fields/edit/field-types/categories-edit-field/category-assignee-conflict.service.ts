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

import { Injectable, inject } from '@angular/core';
import { HttpClient } from '@angular/common/http';
import { firstValueFrom } from 'rxjs';
import { PathHelperService } from 'core-app/core/path-helper/path-helper.service';
import { TurboRequestsService } from 'core-app/core/turbo/turbo-requests.service';
import {
  CATEGORY_ASSIGNEE_CONFLICT_RESOLVED_EVENT,
  type CategoryAssigneeConflictResolution,
} from 'core-common/category-assignee-conflict';
import type { DialogCloseDetail } from 'core-turbo/dialog-stream-action';

export const CATEGORY_ASSIGNEE_CONFLICT_DIALOG_ID = 'category-assignee-conflict-dialog';

export interface ResolvedAssignee {
  id:string;
  name:string;
  href:string;
}

export type CategoryAssigneeOutcome =
  | { action:'none' }
  | { action:'keep' }
  | { action:'assign'; assignee:ResolvedAssignee };

interface ConflictResponse {
  resolution:'none'|'assign'|'ask';
  assignee:ResolvedAssignee|null;
}

const DIALOG_MOUNT_WINDOW_MS = 2000;

const dialogElement = ():HTMLElement|null => document.getElementById(CATEGORY_ASSIGNEE_CONFLICT_DIALOG_ID);

@Injectable({ providedIn: 'root' })
export class CategoryAssigneeConflictService {
  private readonly http = inject(HttpClient);
  private readonly pathHelper = inject(PathHelperService);
  private readonly turboRequests = inject(TurboRequestsService);

  private queue:Promise<unknown> = Promise.resolve();

  /**
   * Resolves which assignee the selected categories imply, asking the user if the server cannot decide.
   * Calls run one after another, as there is a single dialog; a failed call rejects only itself.
   */
  public resolve(projectId:string, categoryIds:string[], assigneeId:string|null):Promise<CategoryAssigneeOutcome> {
    const result = this.queue.then(() => this.run(projectId, categoryIds, assigneeId));
    this.queue = result.catch(() => undefined);

    return result;
  }

  private async run(projectId:string, categoryIds:string[], assigneeId:string|null):Promise<CategoryAssigneeOutcome> {
    const params = new URLSearchParams();
    categoryIds.forEach((id) => params.append('category_ids[]', id));
    if (assigneeId) params.set('assignee_id', assigneeId);

    const url = `${this.pathHelper.projectPath(projectId)}/work_packages/category_assignee_conflict`;
    const response = await firstValueFrom(
      this.http.get<ConflictResponse>(`${url}?${params.toString()}`, { headers: { Accept: 'application/json' } }),
    );

    if (response.resolution === 'assign' && response.assignee) {
      return { action: 'assign', assignee: response.assignee };
    }

    if (response.resolution === 'ask') {
      return this.askUser(`${url}?${params.toString()}`);
    }

    return { action: 'none' };
  }

  private async askUser(url:string):Promise<CategoryAssigneeOutcome> {
    const orphan = dialogElement();
    if (orphan) {
      orphan.remove();
      // Lets the orphan's controller disconnect before this ask starts listening.
      await new Promise((resolve) => { setTimeout(resolve, 0); });
    }

    return new Promise<CategoryAssigneeOutcome>((resolve, reject) => {
      const listeners = new AbortController();
      const watch:{ observer?:MutationObserver; mountTimer?:ReturnType<typeof setTimeout>; seen:boolean } = { seen: false };
      const cleanup = () => {
        listeners.abort();
        watch.observer?.disconnect();
        clearTimeout(watch.mountTimer);
      };
      let settled = false;
      const settle = (outcome:CategoryAssigneeOutcome) => {
        settled = true;
        cleanup();
        resolve(outcome);
      };

      const onResolved = ({ detail }:CustomEvent<CategoryAssigneeConflictResolution>) => {
        if (detail.action === 'assign') {
          settle({
            action: 'assign',
            assignee: {
              id: detail.assigneeId,
              name: detail.assigneeName,
              href: `${this.pathHelper.api.v3.apiV3Base}/users/${detail.assigneeId}`,
            },
          });
        } else {
          settle({ action: 'keep' });
        }
      };

      const onClosed = (event:CustomEvent<DialogCloseDetail>) => {
        if (event.detail.dialog.id === CATEGORY_ASSIGNEE_CONFLICT_DIALOG_ID) {
          settle({ action: 'keep' });
        }
      };

      const checkDialog = () => {
        if (dialogElement()) {
          watch.seen = true;
          clearTimeout(watch.mountTimer);
        } else if (watch.seen) {
          settle({ action: 'keep' });
        }
      };

      watch.observer = new MutationObserver(checkDialog);

      document.addEventListener(CATEGORY_ASSIGNEE_CONFLICT_RESOLVED_EVENT, onResolved, { signal: listeners.signal });
      document.addEventListener('dialog:close', onClosed, { signal: listeners.signal });

      this.turboRequests
        .requestStream(url)
        .then(() => {
          if (settled) return;

          watch.observer?.observe(document.body, { childList: true, subtree: true });
          checkDialog();
          if (!watch.seen) watch.mountTimer = setTimeout(() => settle({ action: 'keep' }), DIALOG_MOUNT_WINDOW_MS);
        })
        .catch((error:unknown) => {
          cleanup();
          reject(error instanceof Error ? error : new Error('Failed to load the assignee dialog.'));
        });
    });
  }
}
