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

import { inject, Injectable } from '@angular/core';
import { HttpClient, HttpErrorResponse } from '@angular/common/http';
import { firstValueFrom } from 'rxjs';
import { PathHelperService } from 'core-app/core/path-helper/path-helper.service';
import { ConfigurationService } from 'core-app/core/config/configuration.service';
import { workPackageContext } from 'core-app/core/ai-actions/work-package-context';

export interface ISubjectSuggestionResource {
  id:string|null;
  _type?:string;
  [attribute:string]:unknown;
}

interface IFormattable {
  raw?:string|null;
}

type ISubjectSuggestionContext = Record<'work_package_id'|'type_id', string>|Record<'project_id'|'type_id', string>;

export class SubjectSuggestionError extends Error {}

const FEATURE_FLAG = 'aiTextActions';
const DEFINITIVE_STATUSES = [204, 400, 403, 404, 422];

@Injectable({ providedIn: 'root' })
export class AiSubjectSuggestionService {
  private http = inject(HttpClient);

  private pathHelper = inject(PathHelperService);

  private configuration = inject(ConfigurationService);

  private availability = new Map<string, Promise<boolean>>();

  available(resource:ISubjectSuggestionResource):Promise<boolean> {
    const context = this.configuration.activeFeatureFlags.includes(FEATURE_FLAG) ? this.context(resource) : null;
    if (!context) {
      return Promise.resolve(false);
    }

    const key = new URLSearchParams(context).toString();
    let available = this.availability.get(key);
    if (!available) {
      available = firstValueFrom(this.http.get(this.pathHelper.aiSubjectSuggestionPath(), { params: context }))
        .then(() => true, (error:unknown) => {
          if (!(error instanceof HttpErrorResponse && DEFINITIVE_STATUSES.includes(error.status))) {
            this.availability.delete(key);
          }
          return false;
        });
      this.availability.set(key, available);
    }

    return available;
  }

  contextKey(resource:ISubjectSuggestionResource):string|null {
    const context = this.context(resource);

    return context && new URLSearchParams(context).toString();
  }

  async suggest(resource:ISubjectSuggestionResource, longTextAttributes:string[]):Promise<string> {
    const context = this.context(resource);
    if (!context) {
      throw new SubjectSuggestionError();
    }

    const body = { ...context, ...this.formValues(resource, longTextAttributes) };

    try {
      const { subject } = await firstValueFrom(
        this.http.post<{ subject:string }>(this.pathHelper.aiSubjectSuggestionPath(), body),
      );
      return subject;
    } catch (error) {
      throw new SubjectSuggestionError(this.errorMessage(error));
    }
  }

  private context(resource:ISubjectSuggestionResource):ISubjectSuggestionContext|null {
    const context = workPackageContext(resource);
    if (!context?.typeId) {
      return null;
    }

    const { workPackageId, projectId, typeId } = context;
    if (workPackageId) {
      return { work_package_id: workPackageId, type_id: typeId };
    }

    return projectId ? { project_id: projectId, type_id: typeId } : null;
  }

  private formValues(resource:ISubjectSuggestionResource, longTextAttributes:string[]) {
    const customFields:Record<string, string> = {};
    longTextAttributes.forEach((attribute) => {
      const id = /^customField(\d+)$/.exec(attribute)?.[1];
      const raw = this.raw(resource[attribute]);
      if (id && raw !== '') {
        customFields[id] = raw;
      }
    });

    return { description: this.raw(resource.description), custom_fields: customFields };
  }

  private raw(value:unknown):string {
    return (value as IFormattable|null|undefined)?.raw ?? '';
  }

  private errorMessage(error:unknown):string {
    if (error instanceof HttpErrorResponse) {
      const message = (error.error as { error?:unknown }|null)?.error;
      return typeof message === 'string' ? message : '';
    }

    return '';
  }
}
