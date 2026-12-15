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

require "spec_helper"

RSpec.describe "Project timeline phase contrast", :js do
  include_context "with axe on Cuprite"

  let(:project) { create(:project) }
  let(:color) { create(:color, hexcode: "#EC038A") }
  let(:definition) { create(:project_phase_definition, name: "Executing", color:) }

  before do
    create(:project_phase, :active, project:, definition:, start_date: Date.current, finish_date: 1.month.from_now.to_date)
  end

  %w[light dark].product([false, true]).each do |theme, contrast|
    it "keeps the phase label readable in #{theme} mode with increased contrast #{contrast}" do
      login_as create(:admin, preferences: { theme:, increase_theme_contrast: contrast })
      visit project_path(project)

      label = ".vis-range.__hl_project_phase_definition_#{definition.id} .vis-item-content"
      expect(page).to have_css(label, text: "Executing")
      expect(page).to be_axe_clean.within(label)
    end
  end
end
