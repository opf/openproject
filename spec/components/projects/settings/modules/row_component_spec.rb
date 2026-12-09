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

RSpec.describe Projects::Settings::Modules::RowComponent, type: :component do
  let(:project) { build_stubbed(:project, enabled_module_names:) }
  let(:enabled_module_names) { %w[work_package_tracking] }
  let(:name) { "activity" }
  let(:required_by) { [] }
  let(:unavailable_dependencies) { [] }

  subject(:rendered_component) do
    render_inline(described_class.new(project:, name:, required_by:, unavailable_dependencies:))
  end

  it "renders a switch named after the module" do
    expect(rendered_component).to have_button accessible_name: "Activity", aria: { pressed: false }
  end

  context "when the module is required by another enabled module" do
    let(:name) { "board_view" }
    let(:required_by) { %w[backlogs] }

    context "and the module is enabled" do
      let(:enabled_module_names) { %w[work_package_tracking board_view backlogs] }

      it "explains why it cannot be disabled instead of rendering a switch" do
        expect(rendered_component).to have_text "The module is active. It cannot be disabled because Backlogs requires it."
        expect(rendered_component).to have_no_button accessible_name: "Boards"
      end
    end

    context "and the module is not enabled" do
      let(:enabled_module_names) { %w[work_package_tracking backlogs] }

      it "renders a switch, so that the module can be enabled" do
        expect(rendered_component).to have_button accessible_name: "Boards", aria: { pressed: false }
        expect(rendered_component).to have_no_text "It cannot be disabled"
      end
    end
  end

  context "when a module the enabled module requires is not available" do
    let(:name) { "backlogs" }
    let(:enabled_module_names) { %w[work_package_tracking board_view backlogs] }
    let(:unavailable_dependencies) { %w[board_view] }

    it "explains why the module no longer works, next to a switch to disable it" do
      expect(rendered_component).to have_button accessible_name: "Backlogs", aria: { pressed: true }
      expect(rendered_component).to have_text "The module no longer works because Boards is not available. " \
                                              "It can only be disabled."
    end
  end
end
