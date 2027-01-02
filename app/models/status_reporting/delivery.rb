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

module StatusReporting
  class Delivery < ApplicationRecord
    self.table_name = "status_reporting_deliveries"

    belongs_to :connection, optional: true
    belongs_to :work_package
    belongs_to :actor, class_name: "User", optional: true

    attr_readonly :delivery_id, :snapshot, :content_digest, :destination_name, :destination_url,
                  :actor_id, :work_package_id, :revision, :period_start, :period_end

    scope :archived, -> { with_snapshot.where.not(acknowledged_at: nil) }
    scope :with_snapshot, -> { where.not(snapshot: nil) }
    scope :awaiting_completion, -> { where(activity_recorded_at: nil, rejected_at: nil) }

    def acknowledged? = acknowledged_at.present?

    def target_work_package_url
      return unless target_work_package_id && destination_url.present?

      uri = URI.parse(destination_url)
      uri.path = "#{uri.path.chomp('/')}/work_packages/#{target_work_package_id}"
      uri.to_s
    end
  end
end
