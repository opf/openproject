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

require "rails_helper"

RSpec.describe Projects::Settings::Modules::IndexComponent, type: :component do
  let(:project) { build_stubbed(:project, enabled_module_names: %w[work_package_tracking board_view backlogs]) }

  subject(:rendered_component) { render_inline(described_class.new(project:)) }

  context "when a module requiring others is no longer available" do
    before do
      allow(OpenProject::AccessControl).to receive(:disabled_project_modules).and_return(%i[backlogs])
    end

    it "does not lock the modules it requires" do
      expect(rendered_component).to have_button accessible_name: "Boards", aria: { pressed: true }
      expect(rendered_component).to have_no_text "Backlogs requires it"
    end

    it "does not list that module" do
      expect(rendered_component).to have_no_button accessible_name: "Backlogs"
    end
  end

  context "when a module the enabled Backlogs requires is disabled by configuration" do
    before do
      allow(OpenProject::AccessControl).to receive(:disabled_project_modules).and_return(%i[board_view])
    end

    it "lists Backlogs, so that it can be disabled" do
      expect(rendered_component).to have_button accessible_name: "Backlogs", aria: { pressed: true }
      expect(rendered_component).to have_text "The module no longer works because Boards is not available."
    end

    it "does not lock the modules Backlogs requires" do
      expect(rendered_component).to have_no_text "Backlogs requires it"
    end
  end
end
