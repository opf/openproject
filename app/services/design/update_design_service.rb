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

module Design
  class UpdateDesignService
    attr_reader :params

    def initialize(params)
      @params = params
    end

    def call
      CustomStyle.transaction do
        set_logo
        set_colors
        set_theme

        custom_style.save!

        ServiceResult.success result: custom_style
      end
    rescue StandardError => e
      ServiceResult.failure message: e.message
    end

    private

    def set_logo
      custom_style.theme_logo = params[:logo].presence
      custom_style.theme_logo_dark = params[:logo_dark].presence
      custom_style.theme_logo_light_high_contrast = params[:logo_light_high_contrast].presence
    end

    def set_colors
      return unless params[:colors]

      # reset all colors if a new theme is set
      if params[:theme].present?
        DesignColor.delete_all
      end

      existing_colors = DesignColor.where(variable: params[:colors].keys).index_by(&:variable)

      params[:colors].each do |variable, hexcode|
        apply_color(existing_colors[variable], variable, hexcode)
      end
    end

    def apply_color(design_color, variable, hexcode)
      if design_color.nil?
        DesignColor.create!(variable:, hexcode:)
      elsif hexcode.blank?
        design_color.destroy!
      elsif design_color.hexcode != hexcode
        design_color.update!(hexcode:)
      end
    end

    def set_theme
      custom_style.theme = params[:theme].presence
    end

    def custom_style
      @custom_style ||= CustomStyle.current || CustomStyle.create!
    end
  end
end
