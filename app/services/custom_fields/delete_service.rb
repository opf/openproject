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

module CustomFields
  class DeleteService < ::BaseServices::Delete
    PROJECTS_PER_JOB = 1_000

    protected

    def persist(service_result)
      return service_result unless lock_custom_field

      project_ids = affected_project_ids

      super.tap { |result| enqueue_journalization(project_ids) if result.success? }
    end

    private

    def lock_custom_field
      model.lock!
      true
    rescue ActiveRecord::RecordNotFound
      false
    end

    def affected_project_ids
      return [] unless model.is_a?(ProjectCustomField)

      project_ids_with_values = model.custom_values.where.not(value: [nil, ""]).pluck(:customized_id)
      project_ids_with_comments = model.comments.where.not(text: [nil, ""]).pluck(:customized_id)

      project_ids_with_values | project_ids_with_comments
    end

    def enqueue_journalization(project_ids)
      project_ids.each_slice(PROJECTS_PER_JOB) do |slice|
        CustomFields::JournalizeProjectDeletionJob.perform_later(project_ids: slice, user_id: user.id)
      end
    end
  end
end
