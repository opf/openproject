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

RSpec.describe Projects::RowComponent, type: :component do
  include Rails.application.routes.url_helpers

  def render_component(...)
    render_inline(described_class.new(...))
  end

  let(:project) { build_stubbed(:project, name: "My Project No. 1", identifier: "myproject_no_1") }
  let(:columns) { [Queries::Projects::Selects::Default.new(:name)] }
  let(:table) do
    instance_double(Projects::TableComponent,
                    columns:,
                    favorited_project_ids: [],
                    project_phase_by_definition: nil)
  end

  let(:user) { build_stubbed(:user) }

  current_user { user }

  subject(:rendered_component) do
    render_component(row: [project, 0], table:)
  end

  describe "Project Name" do
    it "renders the project name as a link" do
      expect(rendered_component).to have_css(
        "a[data-turbo='false'][href='/projects/myproject_no_1']",
        text: "My Project No. 1"
      )
    end
  end

  describe "Custom field comment" do
    shared_let(:custom_field) { create(:project_custom_field, :string, has_comment: true) }

    let(:project) { create(:project) }
    let(:user) { create(:user, member_with_permissions: { project => %i[view_project view_project_attributes] }) }
    let(:table) do
      instance_double(Projects::TableComponent,
                      columns: [Queries::Projects::Selects::CustomComment.new(:"cfc_#{custom_field.id}")],
                      favorited_project_ids: [])
    end

    before do
      custom_field.project_custom_field_project_mappings.create!(project:)
      CustomComment.create!(custom_field:,
                            customized: project,
                            text: '<div><b id="injected">marker</b><style>html { color: red; }</style></div>')
    end

    it "renders the comment as text" do
      expect(rendered_component).to have_no_css("#injected, style", visible: :all)
      expect(rendered_component).to have_text('<b id="injected">marker</b>')
    end
  end

  describe "Menu" do
    context "when the user is anonymous" do
      let(:user) { build_stubbed(:anonymous) }

      it "renders no action menu" do
        expect(rendered_component).to have_no_element "action-menu"
      end
    end

    context "when the user is logged in" do
      it "renders an async Primer ActionMenu shell" do
        expect(rendered_component).to have_element "action-menu"
      end
    end
  end

  describe "project phase columns" do
    let(:project) { create(:project) }
    let(:definition) { create(:project_phase_definition) }
    let(:phase) do
      create(:project_phase,
             project:,
             definition:,
             start_date: Date.new(2024, 12, 1),
             finish_date: Date.new(2024, 12, 13))
    end
    let(:columns) { [Queries::Projects::Selects::ProjectPhase.new(:"project_phase_#{definition.id}")] }

    before do
      allow(table).to receive(:project_phase_by_definition).with(definition, project).and_return(phase)
    end

    context "with permission to view project phases" do
      let(:user) { create(:user, member_with_permissions: { project => %i[view_project_phases] }) }

      it "renders the phase dates" do
        expect(rendered_component).to have_css(
          ".project_phase_#{definition.id}",
          text: /12\/01\/2024.*12\/13\/2024/m
        )
      end

      context "without an active phase for the project" do
        let(:phase) { nil }

        it "leaves the phase cell empty" do
          expect(rendered_component).to have_css(".project_phase_#{definition.id}", text: "")
          expect(rendered_component).to have_no_text("12/01/2024")
        end
      end
    end

    context "without permission to view project phases" do
      let(:user) { create(:user) }

      it "leaves the phase cell empty" do
        expect(rendered_component).to have_css(".project_phase_#{definition.id}", text: "")
        expect(rendered_component).to have_no_text("12/01/2024")
      end
    end
  end

  describe "custom comment columns" do
    let(:project) { create(:project) }
    let(:custom_field) { create(:string_project_custom_field, :has_comment, projects: [project]) }
    let(:columns) { [Queries::Projects::Selects::CustomComment.new(:"cfc_#{custom_field.id}")] }

    before do
      create(:custom_comment, customized: project, custom_field:, text: "Visible project comment")
    end

    context "with permission to view project attributes" do
      let(:user) { create(:user, member_with_permissions: { project => %i[view_project_attributes] }) }

      it "renders the custom comment" do
        expect(rendered_component).to have_css(
          ".cfc_#{custom_field.id}",
          text: "Visible project comment"
        )
      end
    end

    context "without permission to view project attributes" do
      let(:user) { create(:user) }

      it "leaves the custom comment cell empty" do
        expect(rendered_component).to have_css(".cfc_#{custom_field.id}", text: "")
        expect(rendered_component).to have_no_text("Visible project comment")
      end
    end
  end

  describe "custom field columns" do
    let(:project) { create(:project) }
    let(:user) { create(:user, member_with_permissions: { project => %i[view_project_attributes] }) }
    let(:field) { "cf_#{custom_field.id}" }

    let(:columns) { [Queries::Projects::Selects::CustomField.new(:"#{field}")] }

    context "with a weighted item list", with_ee: :weighted_item_lists do
      let(:custom_field) { create(:weighted_item_list_project_custom_field, projects: [project]) }

      it "leaves the cell empty when no value was selected" do
        expect(rendered_component).to have_css(".#{field}", exact_text: "", normalize_ws: true)
      end

      context "with a value" do
        let(:item) { create(:hierarchy_item, parent: custom_field.hierarchy_root, label: "Something", weight: 5) }

        before { create(:custom_value, customized: project, custom_field:, value: item.id) }

        it "renders the item" do
          expect(rendered_component).to have_css(".#{field}", text: "Something (5)")
        end

        context "when the item was deleted" do
          before { item.destroy! }

          it "renders not found" do
            expect(rendered_component).to have_css(".#{field}", text: "#{item.id} not found")
          end
        end
      end
    end

    context "with an empty hierarchy", with_ee: :custom_field_hierarchies do
      let(:custom_field) { create(:hierarchy_project_custom_field, projects: [project]) }

      it "leaves the cell empty when nothing was selected" do
        expect(rendered_component).to have_css(".#{field}", exact_text: "", normalize_ws: true)
      end
    end
  end
end
