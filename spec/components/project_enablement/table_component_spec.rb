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

RSpec.describe ProjectEnablement::TableComponent, type: :component do
  include Rails.application.routes.url_helpers

  shared_let(:active) { create(:project, name: "Bookshop") }
  shared_let(:archived) { create(:project, name: "Attic", active: false) }

  let(:filtered) { false }
  let(:projects) { Project.where(id: [active, archived]).order(:lft) }
  let(:definition) { ProjectEnablementSpecs::TestDefinition.new(subject: projects.ids, user: build_stubbed(:admin)) }
  let(:active_row) { find_test_selector("project-enablement-row-#{active.id}") }
  let(:archived_row) { find_test_selector("project-enablement-row-#{archived.id}") }

  subject(:rendered_component) do
    render_inline(described_class.new(rows: projects.paginate(page: 1, per_page: 10), definition:, filtered:))
  end

  before { rendered_component }

  it "links each project" do
    expect(active_row).to have_link("Bookshop", href: project_path(active))
  end

  it "makes each row a focusable selection item opening its menu on right-click", :aggregate_failures do
    expect(active_row["data-sortable-lists--item-id-value"]).to eq(active.id.to_s)
    expect(active_row["tabindex"]).to eq("0")
    expect(active_row["data-controller"]).to include("contextual-action-menu")
    expect(active_row["aria-keyshortcuts"]).to eq("Shift+F10")
  end

  it "lets rows be selected but not dragged", :aggregate_failures do
    table = page.find_by_id("project-enablement-table")

    expect(table["data-sortable-lists-selection-enabled-value"]).to eq("true")
    expect(table).to match_css("[data-sortable-lists-drag-disabled]")
    expect(table["data-sortable-lists--menu-source-url-value"]).to eq("/widgets/menu")
  end

  it "loads a row's menu for its own project until it opens on a selection" do
    expect(active_row.find("action-menu")[:src]).to eq(definition.path(:menu, ids: [active.id], invoker_id: active.id))
  end

  it "offers neither actions nor a shortcut on archived projects", :aggregate_failures do
    expect(archived_row).not_to have_test_selector("project-enablement-row-menu")
    expect(archived_row["aria-keyshortcuts"]).to be_nil
  end

  context "without any project" do
    let(:projects) { Project.none }

    it "invites adding one" do
      expect(page).to have_text("Not enabled in any project yet")
      expect(page).to have_text("Add a project to enable 'Widget' there.")
    end

    context "when filtered" do
      let(:filtered) { true }

      it "says nothing matched instead" do
        expect(page).to have_text("No matching projects.")
        expect(page).to have_no_text("Add a project to enable")
      end
    end
  end
end
