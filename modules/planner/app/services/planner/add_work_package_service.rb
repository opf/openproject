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
# along with this program; if not, write to the Free Software
# Foundation, Inc., 51 Franklin Street, Fifth Floor, Boston, MA  02110-1301, USA.
#
# See COPYRIGHT and LICENSE files for more details.
#++

module Planner
  # Adds a to-do about a work package. Without a note of its own it is named after the work package, which is
  # not added twice.
  class AddWorkPackageService
    def initialize(user:, project:)
      @user = user
      @project = project
    end

    def call(work_package:, note: nil, description: nil, text_anchor: nil)
      if note.blank? && text_anchor.nil? && added?(work_package)
        return ServiceResult.success(message: I18n.t("planner.already_added"))
      end

      CreateTaskService
        .new(user:, project:)
        .call(work_package:, subject: note, description:, text_anchor:)
        .tap { |call| call.message = I18n.t("planner.added") if call.success? }
    end

    private

    attr_reader :user, :project

    def added?(work_package)
      open_todos = project.work_packages.with_status_open.where(subject: work_package.subject)

      TaskLink.exists?(user:, work_package:, task_id: open_todos.select(:id))
    end
  end
end
