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

module Statuses
  module DeleteDialogs
    class ErrorsComponent < ApplicationComponent
      include OpTurbo::Streamable

      alias_method :status, :model

      options :errors

      def dialog_id = "cannot-delete-status-dialog"

      def reasons
        errors.flat_map do |error|
          [error.message, (archived_projects_reason if error.type == :in_use_by_work_packages)].compact
        end
      end

      def show_work_packages? = errors.of_kind?(:base, :in_use_by_work_packages)

      def show_workflows? = errors.of_kind?(:base, :default_of_workflows)

      private

      # Work packages of archived projects are missing from the work package list.
      def archived_projects_reason
        projects = Project.archived.where(id: WorkPackage.where(status:).select(:project_id)).to_a
        return if projects.empty?

        t("statuses.delete_dialog.errors.archived_projects_html", projects: helpers.archived_projects_urls_for(projects))
      end
    end
  end
end
