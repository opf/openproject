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

module ITSM
  class PortalConfigurationForm < ApplicationForm
    def initialize(default_variant:)
      super()
      @default_variant = default_variant
    end

    form do |f|
      unless @default_variant
        f.check_box(name: :inherit_settings, label: I18n.t("itsm.service_portal.configuration.inherit"),
                    caption: I18n.t("itsm.service_portal.configuration.inherit_hint"))
      end
      f.check_box(name: :enabled, label: I18n.t("itsm.service_portal.configuration.enable"))

      PortalConfiguration::RECEIPT_FIELDS.each do |field|
        f.html_content do
          helpers.render(Primer::Beta::Heading.new(tag: :h3, font_size: 5, mt: 2)) do
            PortalConfiguration.field_label(field)
          end
        end
        f.group(layout: :horizontal) do |row|
          if PortalConfiguration::INPUT_FIELDS.include?(field)
            row.check_box(name: :"collect_#{field}", label: I18n.t("itsm.service_portal.configuration.collect"))
          end
          row.check_box(name: :"show_#{field}", label: I18n.t("itsm.service_portal.configuration.show"))
        end
      end

      f.submit(name: :submit, label: I18n.t(:button_save), scheme: :primary)
    end
  end
end
