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

module WorkPackageTypes
  class CreateContract < BaseContract
    attribute :allow_project_variants
    attribute :color_id
    attribute :default_status_id
    attribute :description
    attribute :is_in_roadmap
    attribute :is_milestone
    attribute :name

    validates :is_milestone, :is_in_roadmap, :allow_project_variants, inclusion: { in: [true, false] }
    # Not a column: it only seeds the base workflow's default status, so only a new type needs one.
    validates :default_status_id, presence: true, if: -> { model.new_record? }
    validate :validate_default_status, if: -> { model.new_record? && model.default_status_id.present? }

    private

    def validate_default_status
      status = Status.find_by(id: model.default_status_id)

      if status.nil?
        errors.add(:default_status_id, :does_not_exist)
      elsif status.is_readonly?
        errors.add(:default_status_id, :readonly)
      end
    end
  end
end
