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
# Foundation, Inc., 51 Franklin Street, Fifth Floor, Boston, MA 02110-1301, USA.
#
# See COPYRIGHT and LICENSE files for more details.
#++

module Repositories
  class MergeRequest < ApplicationRecord
    self.table_name = "repository_merge_requests"

    belongs_to :provider
    belongs_to :repository_user, class_name: "Repositories::User", optional: true

    has_many :merge_request_pipelines, dependent: :destroy
    has_many :pipelines, through: :merge_request_pipelines
    has_one :latest_merge_request_pipeline,
            -> { joins(:pipeline).merge(Pipeline.chronological.reverse_order) },
            class_name: "MergeRequestPipeline",
            inverse_of: false,
            dependent: nil
    has_one :latest_pipeline, through: :latest_merge_request_pipeline, source: :pipeline

    has_many :deploy_status_checks, dependent: :destroy

    has_many :merge_request_work_packages, dependent: :destroy
    has_many :work_packages, through: :merge_request_work_packages

    scope :visible, ->(user = ::User.current) {
      where(id: MergeRequestWorkPackage
                  .where(work_package: WorkPackage.allowed_to(user, :show_repository_content))
                  .select(:merge_request_id))
    }
  end
end
