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

import idFromLink from 'core-app/features/hal/helpers/id-from-link';
import isNewResource from 'core-app/features/hal/helpers/is-new-resource';

export interface IWorkPackageContextResource {
  id:string|null;
  _type?:string;
  type?:unknown;
  project?:unknown;
  $links?:Record<string, unknown>;
}

export interface IWorkPackageContext {
  workPackageId:string|null;
  projectId:string|null;
  typeId:string|null;
}

interface ILinked {
  href?:string|null;
}

export function workPackageContext(resource:IWorkPackageContextResource|undefined):IWorkPackageContext|null {
  if (resource?._type !== 'WorkPackage') {
    return null;
  }

  return {
    workPackageId: isNewResource(resource) ? null : resource.id,
    projectId: linkedId(resource, 'project'),
    typeId: linkedId(resource, 'type'),
  };
}

function linkedId(resource:IWorkPackageContextResource, name:'project'|'type'):string|null {
  const value = resource[name] as ILinked|null|undefined;
  const href = value === undefined ? (resource.$links?.[name] as ILinked|undefined)?.href : value?.href;

  return href ? idFromLink(href) : null;
}
