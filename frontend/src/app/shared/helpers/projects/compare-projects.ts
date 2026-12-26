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

import { ID } from '@datorama/akita';
import { getMetaContent } from 'core-app/core/setup/globals/global-helpers';

export const pinnedProjectId = ():string|null => getMetaContent('pinned_project', null);

export const compareProjects = (a:{ id:ID, name:string }, b:{ id:ID, name:string }):number => {
  const pinned = pinnedProjectId();
  const pinnedFirst = Number(b.id.toString() === pinned) - Number(a.id.toString() === pinned);

  return pinnedFirst || a.name.localeCompare(b.name);
};
