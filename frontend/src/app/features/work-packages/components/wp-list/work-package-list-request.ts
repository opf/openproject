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

import { ApiV3Service } from 'core-app/core/apiv3/api-v3.service';
import { default_excludes } from 'core-app/core/apiv3/endpoints/queries/apiv3-query-paths';
import { HTTPClientParamMap } from 'core-app/features/hal/http/http.interfaces';

export class WorkPackageListRequest {
  static for(
    apiV3:ApiV3Service,
    params:object,
    queryId?:string|null,
    projectIdentifier?:string|null,
  ):WorkPackageListRequest {
    const href = queryId
      ? apiV3.queries.id(queryId).path
      : apiV3.withOptionalProject(projectIdentifier).queries.default.path;

    return new WorkPackageListRequest(href, {
      ...structuredClone(params) as HTTPClientParamMap,
      exclude: default_excludes.join(','),
    });
  }

  readonly queryKey:readonly ['work-packages', 'list', string, Readonly<HTTPClientParamMap>];

  private constructor(
    readonly href:string,
    readonly params:Readonly<HTTPClientParamMap>,
  ) {
    this.queryKey = ['work-packages', 'list', href, params];
  }
}
