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

module Documents
  module ShowEditView
    module PageHeader
      class ConnectionStatusComponent < ApplicationComponent
        include OpPrimer::ComponentHelpers
        include OpTurbo::Streamable

        private

        def unsaved_changes_info
          render(
            Primer::Alpha::Overlay.new(
              title: t("documents.info_line.unsaved_changes"),
              visually_hide_title: true,
              role: :dialog,
              size: :small
            )
          ) do |overlay|
            overlay.with_show_button(
              icon: :info,
              scheme: :invisible,
              size: :small,
              display: :inline_flex,
              vertical_align: :middle,
              mt: -1,
              mb: -1,
              aria: { label: t(:label_more_information) },
              test_selector: "unsaved-changes-info"
            )
            overlay.with_body(pt: 3) { t("documents.info_line.unsaved_changes_explanation") }
          end
        end
      end
    end
  end
end
