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

# Shared examples for pages built on ProjectEnablement::ControllerActions.
#
# The including spec provides:
#   definition    - a fresh ProjectEnablement::Definition of the page's subject
#   enable_in     - a lambda enabling the subject in the given project
#   unauthorized_user - a user the page must turn away
#
# Each page still covers its own toggle-all and anything else its definition customizes.

RSpec.shared_examples_for "a project enablement endpoint" do
  let(:turbo_stream_headers) { { "Accept" => "text/vnd.turbo-stream.html" } }
  let!(:enabled) { create_list(:project, 3).each { enable_in.(it) } }
  let!(:unrelated) { create(:project, name: "Unrelated") }

  def turbo_fragment
    Capybara.string(Nokogiri::HTML(response.parsed_body).css("turbo-stream template").map(&:inner_html).join)
  end

  def node_payload(project) = { nodeId: project.id.to_s }.to_json

  def enabled_ids = definition.enabled_projects.pluck(:id)

  it "shows the last page when the requested page is past it", :aggregate_failures,
     with_settings: { per_page_options: "1,20" } do
    get definition.path(:index, page: 9, per_page: 1)

    expect(response).to have_http_status(:ok)
    expect(page).to have_text("(3 - 3/3)")
    expect(page).to have_test_selector("project-enablement-row-#{enabled.last.id}")
  end

  it "narrows the table to projects matching the search term", :aggregate_failures do
    filters = [{ name_and_identifier: { operator: "~", values: [enabled.first.name] } }].to_json
    get definition.path(:index, filters:), headers: turbo_stream_headers

    expect(turbo_fragment).to have_test_selector("project-enablement-row-#{enabled.first.id}")
    expect(turbo_fragment).not_to have_test_selector("project-enablement-row-#{enabled.second.id}")
  end

  it "offers active projects as candidates, those already enabled disabled", :aggregate_failures do
    get definition.path(:candidates, name: ProjectEnablement::AddFormComponent::FIELD_NAME)

    expect(page).to have_css("[data-node-id='#{unrelated.id}']:not([aria-disabled='true'])")
    expect(page).to have_css("[data-node-id='#{enabled.first.id}'][aria-disabled='true']")
  end

  it "enables the subject in the chosen projects", :aggregate_failures do
    post definition.path(:create), params: { project_ids: [node_payload(unrelated)] }, headers: turbo_stream_headers

    expect(response).to have_http_status(:ok)
    expect(enabled_ids).to include(unrelated.id)
  end

  it "includes the sub-projects when asked to" do
    child = create(:project, parent: unrelated)

    post definition.path(:create),
         params: { project_ids: [node_payload(unrelated)], include_sub_items: "1" },
         headers: turbo_stream_headers

    expect(enabled_ids).to include(unrelated.id, child.id)
  end

  it "keeps the dialog open with a message when nothing was chosen", :aggregate_failures do
    post definition.path(:create), params: { project_ids: ["not json"] }, headers: turbo_stream_headers

    expect(response).to have_http_status(:bad_request)
    expect(turbo_fragment).to have_text(definition.t("add_dialog.no_projects_selected"))
  end

  it "offers removing all selected projects from the menu", :aggregate_failures do
    get definition.path(:menu, ids: enabled.first(2).map(&:id), invoker_id: enabled.first.id)

    expect(response).to have_http_status(:ok)
    expect(page).to have_text(definition.t("actions.remove_from_projects"))
  end

  it "disables the subject in the selected projects only", :aggregate_failures do
    delete definition.path(:destroy, project_ids: enabled.first(2).map(&:id)), headers: turbo_stream_headers

    expect(response).to have_http_status(:ok)
    expect(enabled_ids).to contain_exactly(enabled.last.id)
  end

  context "without permission" do
    current_user { unauthorized_user }

    def request_params(action)
      case action
      when :menu then { ids: [enabled.first.id], invoker_id: enabled.first.id }
      when :create then { project_ids: [node_payload(unrelated)] }
      when :destroy, :removal then { project_ids: [enabled.first.id] }
      when :enable_all then { value: "1" }
      else {}
      end
    end

    { index: :get, new: :get, candidates: :get, menu: :get, removal: :get,
      create: :post, destroy: :delete, enable_all: :post }.each do |action, verb|
      it "forbids #{action}" do
        public_send(verb, definition.path(action, **request_params(action)), headers: turbo_stream_headers)

        expect(response).to have_http_status(:forbidden)
      end
    end

    it "leaves the enabled projects unchanged" do
      delete definition.path(:destroy, project_ids: enabled.map(&:id)), headers: turbo_stream_headers
      post definition.path(:create), params: { project_ids: [node_payload(unrelated)] }, headers: turbo_stream_headers

      expect(enabled_ids).to match_array(enabled.map(&:id))
    end
  end

  it "ignores projects the subject is not enabled in", :aggregate_failures do
    delete definition.path(:destroy, project_ids: [unrelated.id]), headers: turbo_stream_headers

    expect(response).to have_http_status(:unprocessable_content)
    expect(enabled_ids).to match_array(enabled.map(&:id))
  end
end

RSpec.shared_examples_for "a project enablement page" do
  let!(:alpha) { create(:project, name: "Alpha") }
  let!(:beta) { create(:project, name: "Beta") }
  let!(:gamma) { create(:project, name: "Gamma") }
  let!(:delta) { create(:project, name: "Delta", parent: gamma) }

  def enabled_ids = definition.enabled_projects.pluck(:id)

  def row(project) = find_test_selector("project-enablement-row-#{project.id}")

  def toggle(project)
    row(project).click(BrowserPlatform.multi_select_modifier(page), x: 6, y: 6, offset: :top)
  end

  def open_menu_of(project)
    row(project).right_click(x: 6, y: 6, offset: :top)
  end

  def add_project(project, include_sub_items: false)
    find_test_selector("project-enablement-add-button").click

    within_test_selector(ProjectEnablement::AddFormComponent::DIALOG_ID) do
      check I18n.t("filterable_tree_view.include_sub_items") if include_sub_items
      find("[role='treeitem'][data-node-id='#{project.id}']").click
      click_link_or_button I18n.t(:button_add)
    end
  end

  def remove_via_menu(count:)
    find(:menuitem, text: definition.t("actions.#{count > 1 ? :remove_from_projects : :remove_from_project}"),
                    visible: :visible).click

    dialog_id = ProjectEnablement::BulkRemoveDialogComponent::DIALOG_ID
    wait_for_size_animation_completion("##{dialog_id}")
    within "##{dialog_id}" do
      check definition.t("bulk_remove.confirmation", count:)
      click_button definition.t("bulk_remove.submit")
    end
  end

  context "without enabled projects" do
    before { visit definition.path(:index) }

    it "adds a project through the tree dialog" do
      add_project(alpha)

      expect_flash(message: I18n.t(:notice_successful_update))
      expect(page).to have_no_test_selector(ProjectEnablement::AddFormComponent::DIALOG_ID)
      expect(row(alpha)).to have_text("Alpha")
      expect(enabled_ids).to contain_exactly(alpha.id)
    end

    it "adds a parent together with its sub-projects" do
      add_project(gamma, include_sub_items: true)

      expect(row(gamma)).to have_text("Gamma")
      expect(row(delta)).to have_text("Delta")
    end

    it "keeps the dialog open with an error when no project is selected" do
      find_test_selector("project-enablement-add-button").click

      within_test_selector(ProjectEnablement::AddFormComponent::DIALOG_ID) do
        click_link_or_button I18n.t(:button_add)

        expect(page).to have_text(definition.t("add_dialog.no_projects_selected"))
      end

      expect(enabled_ids).to be_empty
    end
  end

  context "with enabled projects" do
    before do
      [alpha, beta, gamma].each { enable_in.(it) }
      visit definition.path(:index)
    end

    it "removes a single project from its context menu" do
      open_menu_of(alpha)
      remove_via_menu(count: 1)

      expect(page).to have_no_test_selector("project-enablement-row-#{alpha.id}")
      expect(enabled_ids).to contain_exactly(beta.id, gamma.id)
    end

    it "removes all selected projects at once" do
      toggle(alpha)
      toggle(beta)
      open_menu_of(beta)
      remove_via_menu(count: 2)

      expect(page).to have_no_test_selector("project-enablement-row-#{alpha.id}")
      expect(page).to have_no_test_selector("project-enablement-row-#{beta.id}")
      expect(row(gamma)).to have_text("Gamma")
      expect(enabled_ids).to contain_exactly(gamma.id)
    end

    it "narrows the list by search" do
      fill_in ProjectEnablement::ControllerActions::NAME_FILTER_KEY, with: "Beta"

      expect(page).to have_no_test_selector("project-enablement-row-#{alpha.id}")
      expect(row(beta)).to have_text("Beta")
    end
  end
end
