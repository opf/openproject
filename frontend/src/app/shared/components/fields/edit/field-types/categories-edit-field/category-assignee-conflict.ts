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

export interface CategoryLike {
  defaultAssignee?:{ href?:string|null }|null;
}

/**
 * Whether the server has to be asked about a default assignee conflict:
 * only if a newly added category has a default assignee other than the current one.
 */
export function needsAssigneeResolution(addedCategories:CategoryLike[], currentAssigneeHref:string|null|undefined):boolean {
  return addedCategories.some((category) => {
    const href = category.defaultAssignee?.href;
    return !!href && href !== currentAssigneeHref;
  });
}

/**
 * Whether categories present when a new work package form opens should resolve the assignee:
 * only while nobody is assigned and the user has not settled the assignee yet.
 */
export function needsInitialResolution(currentAssigneeHref:string|null|undefined, assigneeSettled:boolean):boolean {
  return !currentAssigneeHref && !assigneeSettled;
}
