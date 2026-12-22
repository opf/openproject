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
require_module_spec_helper

RSpec.describe "Keyword search on the search page", :js,
               with_ee: %i[semantic_search],
               with_flag: { llm_connection: true, semantic_search: true },
               with_settings: { llm_features_enabled: true } do
  create_shared_association_defaults_for_work_package_factory

  let(:admin) { create(:admin) }
  let(:project) { create(:project) }

  # No textual overlap with the query: only its embedding can match.
  let!(:semantic_match) { create(:work_package, project:, subject: "Users cannot sign in") }
  # Matches the query textually, but its embedding is far away.
  let!(:text_match) { create(:work_package, project:, subject: "Login problems handbook") }
  let!(:closed_text_match) do
    create(:work_package, project:, subject: "Login problems archive", status: create(:closed_status))
  end

  let(:semantic_index) { create(:semantic_index) }
  let(:checkbox) { find_test_selector("keyword-search-checkbox") }
  let(:table) { Pages::EmbeddedWorkPackagesTable.new(find(".work-packages-embedded-view--container")) }
  let(:filters) { Components::WorkPackages::Filters.new }

  before do
    create(:inference_provider, :with_models)
    create(:llm_feature_binding,
           llm_connection: LlmConnection.current,
           feature_key: "semantic_search",
           semantic_index:)
    create(:work_package_embedding, work_package: semantic_match, semantic_index:, embedding: [0.1, 0.2, 0.3])
    create(:work_package_embedding, work_package: text_match, semantic_index:, embedding: [-0.1, -0.2, -0.3])

    allow(Llm::WorkPackages::SemanticSearch).to receive(:query_vector)
      .and_return(WorkPackageEmbedding.vector_literal([0.1, 0.2, 0.3]))

    login_as(admin)
  end

  def open_advanced_filters
    page.find(".advanced-filters--toggle").click
  end

  it "toggles between the hybrid and the keyword search, keeping the other filters" do
    visit search_path(q: "login problems", filter: "work_packages", scope: "all")
    table.expect_work_package_subject(semantic_match.subject)
    table.expect_work_package_subject(text_match.subject)

    open_advanced_filters
    filters.add_filter_by("Status", "is (OR)", text_match.status.name)
    table.ensure_work_package_not_listed!(closed_text_match)

    expect(checkbox).not_to be_checked
    checkbox.check

    table.expect_work_package_subject(text_match.subject)
    table.ensure_work_package_not_listed!(semantic_match, closed_text_match)
    filters.expect_filter_by("Status", "is (OR)", text_match.status.name)

    checkbox.uncheck

    table.expect_work_package_subject(semantic_match.subject)
    table.expect_work_package_subject(text_match.subject)
    table.ensure_work_package_not_listed!(closed_text_match)
    filters.expect_filter_by("Status", "is (OR)", text_match.status.name)

    filters.remove_filter("status")
    table.expect_work_package_subject(closed_text_match.subject)
    table.expect_work_package_subject(semantic_match.subject)
  end

  context "when on a later page", with_settings: { per_page_options: "1" } do
    let(:pagination) { Components::TablePagination.new }

    it "switches to the keyword search, returning to the first page" do
      visit search_path(q: "login problems", filter: "work_packages", scope: "all")
      pagination.expect_range(1, 1, 3)

      pagination.go_to_page(2)
      pagination.expect_range(2, 2, 3)

      open_advanced_filters
      checkbox.check

      pagination.expect_range(1, 1, 2)
      table.ensure_work_package_not_listed!(semantic_match)
    end
  end

  context "when the user prefers the keyword search" do
    before { admin.pref.update!(search_mode: "keyword") }

    it "switches to the hybrid search, keeping it when filters are added and removed" do
      visit search_path(q: "login problems", filter: "work_packages", scope: "all")
      table.expect_work_package_subject(text_match.subject)
      table.ensure_work_package_not_listed!(semantic_match)

      open_advanced_filters
      expect(checkbox).to be_checked
      checkbox.uncheck
      table.expect_work_package_subject(semantic_match.subject)

      filters.add_filter_by("Project", "is (OR)", project.name)
      table.expect_work_package_subject(semantic_match.subject)
      table.expect_work_package_subject(text_match.subject)

      filters.remove_filter("project")
      table.expect_work_package_subject(semantic_match.subject)
      table.expect_work_package_subject(text_match.subject)
      expect(checkbox).not_to be_checked
    end
  end

  context "with the feature flag off", with_flag: { semantic_search: false } do
    it "does not offer the keyword search checkbox" do
      visit search_path(q: "login problems", filter: "work_packages", scope: "all")
      table.expect_work_package_subject(text_match.subject)

      open_advanced_filters
      expect(page).to have_field("filter-by-text-input")
      expect(page).not_to have_test_selector("keyword-search-checkbox")
    end
  end
end
