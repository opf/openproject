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

module Categories
  class DeleteService < ::BaseServices::Delete
    WORK_PACKAGES_PER_JOB = 1_000

    protected

    def persist(service_result)
      return service_result unless lock_category

      ids = affected_work_package_ids
      super.tap { |result| enqueue_journalization(ids) if result.success? && ids.any? }
    end

    def destroy(category)
      category.destroy(params[:reassign_to])
    end

    private

    def lock_category
      model.lock!
      true
    rescue ActiveRecord::RecordNotFound
      false
    end

    def affected_work_package_ids
      model.work_package_categories.pluck(:work_package_id) | model.work_packages.pluck(:id)
    end

    def enqueue_journalization(work_package_ids)
      work_package_ids.each_slice(WORK_PACKAGES_PER_JOB) do |slice|
        Categories::JournalizeDeletionJob.perform_later(work_package_ids: slice,
                                                        category_id: model.id,
                                                        category_name: model.name,
                                                        user_id: user.id)
      end
    end
  end
end
