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

module Attachments
  class UpdateContract < ::ModelContract
    attribute :display_name
    attribute :description

    validate :validate_user_allowed_to_update
    validate :validate_display_name, if: -> { model.display_name_changed? && !model.display_name.nil? }

    private

    def validate_user_allowed_to_update
      errors.add :base, :error_unauthorized unless model.deletable?(user)
    end

    def validate_display_name
      if model.display_name.blank?
        errors.add :display_name, :blank
      elsif !File.extname(model.display_name).casecmp?(File.extname(model.stored_filename))
        errors.add :display_name, :extension_changed
      end
    end
  end
end
