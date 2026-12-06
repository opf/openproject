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

import { HttpErrorResponse } from '@angular/common/http';
import { inject, Injectable } from '@angular/core';
import { hashKey, QueryClient } from '@tanstack/angular-query';
import { fromEvent, lastValueFrom, Observable } from 'rxjs';
import { map, takeUntil } from 'rxjs/operators';
import { QueryResource } from 'core-app/features/hal/resources/query-resource';
import { HalError } from 'core-app/features/hal/services/hal-error';
import { HalResourceService } from 'core-app/features/hal/services/hal-resource.service';
import { WorkPackageListRequest } from './work-package-list-request';

/**
 * The cached data is the response text. Building a HAL resource writes into its source,
 * so every consumer gets a resource built from its own parse of that text.
 *
 * A load never joins a request that was sent before it was asked for: the caller may be
 * reloading after a change that the earlier request does not show yet.
 */
@Injectable({ providedIn: 'root' })
export class WorkPackageListLoader {
  private readonly queryClient = inject(QueryClient);
  private readonly halResources = inject(HalResourceService);
  private readonly fetching = new Set<string>();

  load(request:WorkPackageListRequest):Observable<QueryResource> {
    return new Observable<QueryResource>((subscriber) => {
      const hash = hashKey(request.queryKey);

      if (this.fetching.has(hash)) {
        return this.text(request)
          .pipe(map((body) => this.build(request, body)))
          .subscribe(subscriber);
      }

      this.fetching.add(hash);
      this.queryClient
        .fetchQuery({
          queryKey: request.queryKey,
          queryFn: ({ signal }) => lastValueFrom(this.text(request).pipe(takeUntil(fromEvent(signal, 'abort')))),
          staleTime: 0,
        })
        .then((body) => {
          if (subscriber.closed) return;
          subscriber.next(this.build(request, body));
          subscriber.complete();
        })
        .catch((error:unknown) => subscriber.error(error));

      return () => {
        this.fetching.delete(hash);
        void this.queryClient.cancelQueries({ queryKey: request.queryKey, exact: true });
      };
    });
  }

  private text(request:WorkPackageListRequest):Observable<string> {
    return this.halResources.getText(request.href, request.params);
  }

  private build(request:WorkPackageListRequest, body:string):QueryResource {
    let source:unknown;

    try {
      source = JSON.parse(body);
    } catch (error) {
      throw new HalError(new HttpErrorResponse({ error: { error, text: body }, status: 200, url: request.href }), null);
    }

    return this.halResources.createHalResource<QueryResource>(source);
  }
}
