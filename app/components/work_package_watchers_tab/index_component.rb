# frozen_string_literal: true

#-- copyright
# OpenProject is an open source project management software.
# Copyright (C) the OpenProject GmbH
#
# This program is free software; you can redistribute it and/or
# modify it under the terms of the GNU General Public License version 3.
#
# OpenProject is a fork of ChiliProject, which is a fork of Redmine. The copyright follows:
# Copyright (C) 2006-2013 Jean-Philippe Lang
# Copyright (C) 2010-2013 the ChiliProject Team
#
# This program is free software; you can redistribute it and/or
# modify it under the terms of the GNU General Public License
# as published by the Free Software Foundation; either version 2
# of the License, or (at your option) any later version.
#
# This program is distributed in the hope that it will be useful,
# but WITHOUT ANY WARRANTY; without even the implied warranty of
# MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
# GNU General Public License for more details.
#
# You should have received a copy of the GNU General Public License
# along with this program. If not, see <https://www.gnu.org/licenses/>.
#
# See COPYRIGHT and LICENSE files for more details.
#++

class WorkPackageWatchersTab::IndexComponent < ApplicationComponent
  FRAME_ID = "work-package-watchers-tab-content"

  include ApplicationHelper
  include OpPrimer::ComponentHelpers
  include OpTurbo::Streamable

  attr_reader :work_package

  def initialize(work_package:)
    super()

    @work_package = work_package
  end

  def self.wrapper_key
    FRAME_ID
  end

  def watchers
    @watchers ||= work_package.watcher_users.merge(Principal.not_locked)
  end

  private

  def allowed_to_view?
    helpers.current_user.allowed_in_project?(:view_work_package_watchers, work_package.project)
  end

  def allowed_to_add?
    helpers.current_user.allowed_in_project?(:add_work_package_watchers, work_package.project)
  end

  def allowed_to_remove?
    helpers.current_user.allowed_in_project?(:delete_work_package_watchers, work_package.project)
  end

  def row_test_selector(watcher)
    "op-watcher-row-#{watcher.id}"
  end
end
