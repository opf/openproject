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

module AI
  module TextTransforms
    class ResultPaneComponent
      class Body < Section
        BANNER_SCHEMES = { "stopped" => :warning, "failed" => :danger }.freeze

        private

        def banner_scheme
          BANNER_SCHEMES[state]
        end

        def banner_title
          label(:"#{state}_title")
        end

        def banner_description
          state == "stopped" ? label(:stopped_description) : pane.error_message
        end

        def text?
          %w[generating done].include?(state)
        end

        def mentions_converted?
          done? && pane.mentions_converted?
        end

        def mentions_converted_note
          label(pane.copy_only? ? :mentions_converted_copy_only : :mentions_converted)
        end

        def output
          helpers.format_text(pane.applicable_text, object: pane.work_package, project: pane.project,
                                                    untrusted_source: true, disable_macro_expansion: true)
        end
      end
    end
  end
end
