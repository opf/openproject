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
# Foundation, Inc., 51 Franklin Street, Fifth Floor, Boston, MA  02110-1301, USA.
#
# See COPYRIGHT and LICENSE files for more details.
#++

module Planner
  # A small submit button with one of the Material Symbols that Octicons has no counterpart for.
  class SymbolButtonComponent < ApplicationComponent
    PATHS = {
      add_task: "M12,22q-2.07,0-3.9-0.79q-1.82-0.79-3.17-2.14Q3.58,17.73 2.79,15.9T2,12Q2,9.92 2.79,8.1Q3.58,6.2" \
                "7 4.93,4.93Q6.28,3.57 8.1,2.79Q9.93,2 12,2q1.63,0 3.08,0.47T17.75,3.8L16.3,5.27q-0.95-0.6-2.03-" \
                "0.94T12,4Q8.68,4 6.34,6.34T4,12t2.34,5.66T12,20q0.8,0 1.55-0.15T15,19.43l1.5,1.52q-1.02,0.5-2.1" \
                "5,0.78T12,22Zm7-2V17H16V15h3V12h2v3h3v2H21v3H19Zm-8.4-3.4L6.35,12.35l1.4-1.4L10.6,13.8l10-10.03" \
                "L22,5.18L10.6,16.6Z",
      playlist_add: "M14,10H3v2h11V10ZM14,6H3v2h11V6ZM18,14V10H16v4H12v2h4v4h2V16h4V14H18ZM3,16h7V14H3v2Z"
    }.freeze

    def initialize(symbol, id:, label:, classes:, test_selector: id)
      super()

      @symbol = symbol
      @id = id
      @label = label
      @classes = classes
      @test_selector = test_selector
    end

    def call
      button = tag.button(icon, id:, type: :submit, class: "Button Button--iconOnly Button--small #{classes}",
                                aria: { label: }, data: { test_selector: })

      safe_join([button, render(Primer::Alpha::Tooltip.new(for_id: id, type: :label, text: label))])
    end

    private

    attr_reader :symbol, :id, :label, :classes, :test_selector

    def icon
      tag.svg(tag.path(d: PATHS.fetch(symbol)), class: "octicon Button-visual", viewBox: "0 0 24 24", width: 16, height: 16,
                                                fill: "currentColor", aria: { hidden: true })
    end
  end
end
