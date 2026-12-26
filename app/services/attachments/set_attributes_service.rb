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
  class SetAttributesService < ::BaseServices::SetAttributes
    def set_attributes(params)
      # Don't set the content type manually,
      # we always want to infer it
      super(params.except :content_type)

      normalize_display_name if model.display_name_changed? && model.display_name.present?
    end

    def set_default_attributes(_params)
      model.author = user if model.author.nil?

      model.change_by_system do
        model.status = model.internal_container? ? :scanned : :uploaded
      end
    end

    private

    def normalize_display_name
      name = CarrierWave::SanitizedFile.new(nil).send(:sanitize, model.display_name.strip)

      model.display_name = name == model.stored_filename ? nil : name
    end
  end
end
