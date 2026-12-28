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

RSpec.describe "Search", :js, with_settings: { per_page_options: "5" } do
  include Components::Autocompleter::NgSelectAutocompleteHelpers

  create_shared_association_defaults_for_work_package_factory

  def char_for(integer)
    ("a".ord + integer - 1).chr * 5
  end

  shared_let(:admin) { create(:admin) }
  shared_let(:project) { create(:project) }
  shared_let(:work_packages) do
    (1..22).map do |n|
      Timecop.freeze("2016-11-21 #{n}:00".to_datetime) do
        subject = "Subject #{char_for(n)} WP"
        create(:work_package,
               subject:,
               project:)
      end
    end
  end

  let(:user) { admin }
  let(:searchable) { true }
  let(:is_filter) { true }

  let(:custom_field_text_value) { "cf text value" }
  let!(:custom_field_text) do
    create(:text_wp_custom_field,
           is_filter:,
           searchable:).tap do |custom_field|
      work_packages.first.type.default_variant.custom_field_ids |= [custom_field.id]

      create(:work_package_custom_value,
             custom_field:,
             customized: work_packages[0],
             value: custom_field_text_value)
    end
  end
  let(:custom_field_string_value) { "cf string value" }
  let!(:custom_field_string) do
    create(:string_wp_custom_field,
           is_for_all: true,
           is_filter:,
           searchable:).tap do |custom_field|
      custom_field.save
      work_packages.first.type.default_variant.custom_field_ids |= [custom_field.id]

      create(:work_package_custom_value,
             custom_field:,
             customized: work_packages[1],
             value: custom_field_string_value)
    end
  end

  let(:global_search) { Components::GlobalSearch.new }

  let(:query) { "Subject" }

  let(:params) { [project, { q: query }] }

  let(:run_visit) { true }

  def expect_range(param_a, param_b)
    (param_a..param_b).each do |n|
      expect(page).to have_text("Subject #{char_for(n)} WP")
      expect(page).to have_css("a[href*='#{work_package_path(work_packages[n - 1])}']")
    end
  end

  def search_in_global_scope(query)
    global_search.search(query)
    global_search.submit_in_global_scope
  end

  def open_advanced_filters
    page.find(".advanced-filters--toggle").click
  end

  before do
    project.reload

    login_as user

    visit search_path(*params) if run_visit
  end

  describe "autocomplete" do
    let!(:other_work_package) { create(:work_package, subject: "Other work package", project:) }

    it "provides suggestions" do
      global_search.search(query, submit: false)

      # Suggestions shall show latest WPs first.
      global_search.expect_work_package_option(work_packages[21])
      #  and show maximum 10 suggestions.
      global_search.expect_work_package_option(work_packages[2])
      global_search.expect_no_work_package_option(work_packages[1])
      # and unrelated work packages shall not get suggested
      global_search.expect_no_work_package_option(other_work_package)

      target_work_package = work_packages.last

      # If no direct match is available, the first option is marked
      global_search.expect_in_project_and_subproject_scope_marked

      # Expect redirection when WP is selected from results
      global_search.search(target_work_package.subject, submit: false)

      # Even though there is a work package named the same, we did not search by id
      # and thus the work package is not selected.
      global_search.expect_in_project_and_subproject_scope_marked

      # But we can open it by clicking
      global_search.click_work_package(target_work_package)

      expect(page)
        .to have_css(".subject", text: target_work_package.subject)

      expect(page)
        .to have_current_path project_work_package_path(target_work_package.project, target_work_package, "activity")

      search_target = work_packages.last

      # Typing a work package id shall find that work package
      global_search.search(search_target.display_id.to_s, submit: false)

      # And it shall be marked as the direct hit.
      global_search.expect_work_package_marked(search_target)

      # And the direct hit is opened when enter is pressed
      global_search.submit_with_enter

      expect(page)
        .to have_css(".subject", text: search_target.subject)

      expect(page)
        .to have_current_path project_work_package_path(search_target.project, search_target, "activity")

      # Typing a hash sign before an ID shall only suggest that work package and (no hits within the subject)
      global_search.search("##{search_target.id}", submit: false)

      global_search.expect_work_package_marked(search_target)

      # Expect to have 3 project scope selecting menu entries
      global_search.expect_scope("In this project ↵")
      global_search.expect_scope("In this project + subprojects ↵")
      global_search.expect_scope("In all projects ↵")

      # Selection project scope 'In all projects' redirects away from current project.
      global_search.submit_in_global_scope
      expect(page).to have_current_path(%r{/search}, ignore_query: true)
      expect(page).to have_current_query_params(
        "q" => "##{search_target.id}",
        "filter" => "work_packages",
        "scope" => "all"
      )
    end

    it "announces the number of items via aria-live" do
      global_search.search("Subject")

      wait_for do
        page.evaluate_script("document.querySelector('live-region').shadowRoot.textContent")
      end.to match(/\d+ items available/)
    end

    context "with semantic work package IDs", with_settings: { work_packages_identifier: "semantic" } do
      let(:semantic_project) { create(:project, :semantic) }
      let!(:semantic_wp) { create(:work_package, subject: "Semantic direct hit", project: semantic_project) }

      it "marks the work package typed by its semantic ID as the direct hit" do
        global_search.search(semantic_wp.reload.identifier, submit: false)

        global_search.expect_work_package_marked(semantic_wp)
      end
    end
  end

  describe "search for work packages" do
    context "when searching in all projects" do
      let(:params) { [project, { q: query, work_packages: 1 }] }

      context "as custom fields not searchable" do
        let(:searchable) { false }

        it "does not find WP via custom fields" do
          search_in_global_scope("text")
          table = Pages::EmbeddedWorkPackagesTable.new(find(".work-packages-embedded-view--container"))
          table.ensure_work_package_not_listed!(work_packages[0])
          table.ensure_work_package_not_listed!(work_packages[1])
        end
      end

      context "as custom fields are no filters" do
        let(:is_filter) { false }

        it "finds WP global custom fields" do
          search_in_global_scope("string")
          table = Pages::EmbeddedWorkPackagesTable.new(find(".work-packages-embedded-view--container"))
          table.ensure_work_package_not_listed!(work_packages[0])
          table.expect_work_package_subject(work_packages[1].subject)
        end

        it "finds WP non global custom fields" do
          search_in_global_scope("text")
          table = Pages::EmbeddedWorkPackagesTable.new(find(".work-packages-embedded-view--container"))
          table.ensure_work_package_not_listed!(work_packages[1])
          table.expect_work_package_subject(work_packages[0].subject)
        end
      end

      context "when custom fields are searchable" do
        it "finds WP global custom fields" do
          search_in_global_scope("string")
          table = Pages::EmbeddedWorkPackagesTable.new(find(".work-packages-embedded-view--container"))
          table.ensure_work_package_not_listed!(work_packages[0])
          table.expect_work_package_subject(work_packages[1].subject)
        end

        it "finds WP non global custom fields" do
          search_in_global_scope("text")
          table = Pages::EmbeddedWorkPackagesTable.new(find(".work-packages-embedded-view--container"))
          table.ensure_work_package_not_listed!(work_packages[1])
          table.expect_work_package_subject(work_packages[0].subject)
        end
      end

      describe "by #id" do
        let(:work_package) { work_packages.last }

        it "loads the WP results table with the correct WP" do
          search_in_global_scope("##{work_package.id}")
          table = Pages::EmbeddedWorkPackagesTable.new(find(".work-packages-embedded-view--container"))
          table.ensure_work_package_not_listed!(*work_packages[0...-1])
          table.expect_work_package_subject(work_package.subject)
        end

        context "when submitting without autocomplete" do
          it "loads the WP in full view" do
            global_search.search "##{work_package.id}"
            global_search.expect_work_package_marked(work_package)
            global_search.submit_with_enter

            wp_page = Pages::FullWorkPackage.new(work_package)
            wp_page.expect_subject
          end
        end
      end

      context "when a work package is closed", driver: :rack_test, js: false do
        let(:params) { [{ q: query, scope: "all" }] }
        let(:run_visit) { false }
        let(:work_package) { work_packages.last }

        before do
          work_package.update(status: create(:closed_status))
          visit search_path(*params)
        end

        it "marks the closed work package" do
          within "dt.work_package-closed" do
            expect(page).to have_link(text: Regexp.new(work_package.status.name))
          end
        end
      end
    end

    context "for project search" do
      let(:subproject) { create(:project, parent: project) }
      let!(:other_work_package) do
        create(:work_package, subject: "Other work package", project: subproject)
      end

      let(:filters) { Components::WorkPackages::Filters.new }
      let(:columns) { Components::WorkPackages::Columns.new }
      let(:top_menu) { Components::Projects::TopMenu.new }

      it "shows a work package table with correct results" do
        # Search without subprojects
        global_search.search query
        global_search.submit_in_current_project

        # Expect that the "All" tab is selected.
        global_search.expect_active_tab :work_packages

        expect(page).to have_current_path(%r{/#{project.identifier}/search}, ignore_query: true)
        expect(page).to have_current_query_params(
          "q" => query,
          "filter" => "work_packages",
          "scope" => "current_project"
        )

        table = Pages::EmbeddedWorkPackagesTable.new(find(".work-packages-embedded-view--container"))
        table.expect_work_package_count(5) # because we set the page size to this
        # Expect order to be from newest to oldest.
        table.expect_work_package_listed(*work_packages[17..22]) # This line ensures that the table is completely rendered.
        table.expect_work_package_order(*work_packages[17..22].map { |wp| wp.id.to_s }.reverse)

        # Expect that "Advanced filters" can refine the search:
        filters.expect_closed
        open_advanced_filters
        filters.expect_open
        # As the project has a subproject, the filter for subprojectId is expected to be active.
        filters.expect_filter_by "subprojectId", "is empty", nil, "subprojectId"
        filters.add_filter_by("Subject",
                              "contains",
                              [work_packages.last.subject],
                              "subject")
        table.expect_work_package_listed(work_packages.last)
        filters.remove_filter("subject")
        table.expect_work_package_listed(*work_packages[17..22]) # This line ensures that the table is completely rendered.
        page.find_by_id("filter-by-text-input").set(work_packages[5].subject)
        table.expect_work_package_subject(work_packages[5].subject)
        table.ensure_work_package_not_listed!(work_packages.last)

        # clearing the text filter and searching by a just a custom field works
        page.find_by_id("filter-by-text-input").set("")
        table.expect_work_package_listed(*work_packages[17..22]) # This line ensures that the table is completely rendered.
        filters.add_filter_by(custom_field_string.name,
                              "is",
                              [custom_field_string_value],
                              "customField#{custom_field_string.id}")

        table.expect_work_package_subject(work_packages[1].subject)

        # Expect that a fresh global search will reset the advanced filters, i.e. that they are closed
        global_search.search work_packages[6].subject, submit: true

        expect(page).to have_text "Search for \"#{work_packages[6].subject}\" in #{project.name}"

        table.ensure_work_package_not_listed!(work_packages[5])
        table.expect_work_package_subject(work_packages[6].subject)

        filters.expect_closed
        # ...and that advanced filter shall have copied the global search input value.
        open_advanced_filters
        filters.expect_open

        # Expect that changing the search term without using the autocompleter will leave the project scope unchanged
        # at current_project.
        global_search.search other_work_package.subject, submit: true

        expect(page).to have_text "Search for \"#{other_work_package.subject}\" in #{project.name}"

        # and expect that subproject's work packages will not be found
        table.ensure_work_package_not_listed! other_work_package

        expect(page).to have_current_query_params(
          a_hash_including(
            "q" => "Other work package",
            "filter" => "work_packages",
            "scope" => "current_project"
          )
        )

        # Expect to find custom field values
        # ...for type: text
        global_search.search custom_field_text_value, submit: true
        table.ensure_work_package_not_listed! work_packages[1]
        table.expect_work_package_subject(work_packages[0].subject)
        # ... for type: string
        global_search.search custom_field_string_value, submit: true
        table.expect_work_package_subject(work_packages[1].subject)
        table.ensure_work_package_not_listed! work_packages[0]

        # Change to project scope to include subprojects
        global_search.search other_work_package.subject
        global_search.submit_in_project_and_subproject_scope

        # Expect that the "Work packages" tab is selected.
        global_search.expect_active_tab :work_packages

        expect(page).to have_text "Search for \"#{other_work_package.subject}\" in #{project.name} and all subprojects"

        # Expect that the project scope is not set and work_packages module continues to stay selected.
        expect(page).to have_current_path(%r{/#{project.identifier}/search}, ignore_query: true)
        expect(page).to have_current_query_params(
          a_hash_including(
            "q" => "Other work package",
            "filter" => "work_packages",
            "scope" => ""
          )
        )

        table = Pages::EmbeddedWorkPackagesTable.new(find(".work-packages-embedded-view--container"))
        table.expect_work_package_count(1)
        table.expect_work_package_subject(other_work_package.subject)

        # Change project context to subproject
        top_menu.toggle
        top_menu.expect_open
        top_menu.search_and_select subproject.name
        top_menu.expect_current_project subproject.name

        global_search.search(query)
        global_search.submit_in_current_project

        filters.expect_closed
        open_advanced_filters
        filters.expect_open
        # As the current project (the subproject) has no subprojects, the filter for subprojectId is expected to be unavailable.
        filters.expect_no_filter_by "subprojectId", "subprojectId"
      end
    end

    context "for a project search with attachments" do
      let!(:attachment) do
        create(:attachment,
               container: work_packages[9]).tap do |a|
          Attachment
            .where(id: a.id)
            .update_all(["fulltext = ?, fulltext_tsv = to_tsvector(?, ?)",
                         attachment_text,
                         "english",
                         attachment_text])
        end
      end
      let(:query) { "word" }
      let(:attachment_text) { "A text with the #{query} included" }

      it "finds work packages with attachments" do
        global_search.search query
        global_search.submit_in_project_and_subproject_scope

        global_search.open_tab :work_packages

        table = Pages::EmbeddedWorkPackagesTable.new(find(".work-packages-embedded-view--container"))
        table.ensure_work_package_not_listed!(work_packages[0])
        table.ensure_work_package_not_listed!(work_packages[1])
        table.expect_work_package_listed(work_packages[9])

        global_search.open_tab "All"

        expect(page)
          .to have_text attachment_text

        expect(page)
          .to have_css(".search-highlight", text: query)
      end
    end

    context "when filtering on a page other than the first", with_settings: { per_page_options: "1" } do
      let!(:match) { create(:work_package, project:, subject: "Login problems handbook") }
      let!(:other_match) { create(:work_package, project:, subject: "Login problems archive") }

      let(:params) { [{ q: "login problems", filter: "work_packages", scope: "all" }] }
      let(:filters) { Components::WorkPackages::Filters.new }
      let(:pagination) { Components::TablePagination.new }

      it "keeps the search text and returns to the first page" do
        pagination.go_to_page(2)
        pagination.expect_range(2, 2, 2)

        open_advanced_filters
        filters.add_filter_by("Status", "is (OR)", match.status.name)

        pagination.expect_range(1, 1, 2)
      end
    end
  end

  describe "when semantic work package IDs are active",
           driver: :rack_test, js: false, with_settings: { work_packages_identifier: "semantic" } do
    let(:run_visit) { false }
    let(:semantic_project) { create(:project, :semantic) }
    let(:semantic_wp) do
      create(:work_package, subject: "SemanticIdentifierTest WP", project: semantic_project)
    end

    before do
      semantic_wp
      visit search_path(scope: "all", q: "SemanticIdentifierTest")
    end

    it "links results to the semantic identifier URL, not the numeric ID" do
      identifier = semantic_wp.reload.identifier

      within("dt.work_package-edit") do
        expect(page).to have_link(href: %r{/work_packages/#{Regexp.escape(identifier)}(?:$|[#?])})
        expect(page).to have_no_link(href: %r{/work_packages/#{semantic_wp.id}(?:$|[#?])})
      end
    end
  end

  describe "search for notes", driver: :rack_test, js: false do
    let(:work_package) { work_packages[0] }
    let!(:note_one) do
      create(:work_package_journal,
             journable_id: work_package.id,
             notes: "Test note 1",
             version: 2)
    end
    let!(:note_two) do
      create(:work_package_journal,
             journable_id: work_package.id,
             notes: "Special note 2",
             version: 3)
    end

    it "highlights last note" do
      visit search_path(q: "note", scope: "all")

      within("dt.work_package-note + dd") do
        expect(page).to have_css(".description", text: note_two.notes)
      end

      # links to work package with anchor to highlighted note
      within("dt.work_package-note") do
        expect(page).to have_link(href: work_package_path(work_package, anchor: "note-2"))
      end
    end
  end

  describe "search for projects" do
    let!(:searched_for_project) { create(:project, name: "Searched for project") }
    let!(:other_project) { create(:project, name: "Other project") }

    subject do
      search_in_global_scope(query)
      page.find("body").send_keys(:escape)
      expect(page).to have_no_css(".global-search .ng-dropdown-panel", visible: :visible)

      within_test_selector("search-tabs") do
        click_on "Projects"
      end
    end

    shared_examples "finds the project" do
      it "finds the project" do
        subject
        expect(page)
          .to have_link(searched_for_project.name)

        expect(page)
          .to have_no_link(other_project.name)
      end
    end

    shared_examples "does not find the project" do
      it "does not find the project" do
        subject
        expect(page)
          .to have_no_link(searched_for_project.name)

        expect(page)
          .to have_no_link(other_project.name)
      end
    end

    context "when globally" do
      let(:query) { "Searched" }

      it_behaves_like "finds the project"

      describe "searching for list project custom field", driver: :rack_test, js: false do
        let(:possible_values) { %w[Value1 Value2 Value3] }
        let!(:project_list_cf) do
          create(:list_project_custom_field,
                 multi_value: true,
                 projects: [searched_for_project],
                 possible_values:,
                 searchable:).tap do |cf|
            searched_for_project.update(
              custom_field_values: { cf.id => cf.possible_values.pluck(:id).first(2) }
            )
          end
        end
        let(:query) { project_list_cf.possible_values.pick(:value) }

        subject do
          visit search_path(q: query, scope: "all", filter: "projects")
        end

        it_behaves_like "finds the project"

        context "when searchable is false" do
          let(:searchable) { false }

          it_behaves_like "does not find the project"
        end

        context "when not enabled for project" do
          before do
            ProjectCustomFieldProjectMapping.destroy_all
          end

          it_behaves_like "does not find the project"
        end

        context "when using % in the query string the escaping works correctly and" do
          let(:query) { "%#{project_list_cf.possible_values.pick(:value)}" }

          it_behaves_like "does not find the project"
        end

        context "when the value contains a % character" do
          let(:possible_values) { %w[%Value1 Value2 Value3] }

          it_behaves_like "finds the project"
        end
      end
    end
  end

  describe "pagination", driver: :rack_test, js: false do
    context "for project wide search" do
      it "works" do
        expect_range 13, 22

        click_on "Next", match: :first
        expect_range 11, 12
        expect(page).to have_current_path /\/projects\/#{project.identifier}\/search/

        click_on "Previous", match: :first
        expect_range 13, 22
        expect(page).to have_current_path /\/projects\/#{project.identifier}\/search/
      end
    end

    context 'for global "All" search' do
      before do
        login_as user

        visit "/search?q=#{query}"
      end

      it "works" do
        expect_range 13, 22

        click_on "Next", match: :first
        expect_range 11, 12

        click_on "Previous", match: :first
        expect_range 13, 22
      end
    end
  end

  describe "when params escaping" do
    let(:wp1) { create(:work_package, subject: "Foo && Bar", project:) }
    let(:wp2) { create(:work_package, subject: "Foo # Bar", project:) }
    let(:wp3) { create(:work_package, subject: "Foo &# Bar", project:) }
    let(:wp4) { create(:work_package, subject: %(Foo '' "" \(\) Bar), project:) }
    let!(:work_packages) { [wp1, wp2, wp3, wp4] }
    let(:table) { Pages::EmbeddedWorkPackagesTable.new(find(".work-packages-embedded-view--container")) }

    let(:run_visit) { false }

    before do
      visit home_path
    end

    it "properly transmits parameters used in URL query" do
      global_search.search "Foo &"
      # Bug in ng-select causes highlights to break up entities
      global_search.find_option "Foo && Bar"
      global_search.find_option "Foo &# Bar"
      global_search.expect_global_scope_marked
      global_search.submit_in_global_scope

      table.expect_work_package_listed(wp1, wp3)
      table.ensure_work_package_not_listed! wp2

      global_search.search "# Bar"
      global_search.find_option "Foo # Bar"
      global_search.find_option "Foo &# Bar"
      global_search.submit_in_global_scope
      table.expect_work_package_listed(wp2)
      table.ensure_work_package_not_listed! wp1

      global_search.search "&"
      # Bug in ng-select causes highlights to break up entities
      global_search.find_option "Foo && Bar"
      global_search.find_option "Foo &# Bar"
      global_search.submit_in_global_scope
      table.expect_work_package_listed(wp1, wp3)
      table.ensure_work_package_not_listed! wp2

      global_search.search '""'
      global_search.find_option wp4.subject
      global_search.submit_in_global_scope
      table.expect_work_package_listed(wp4)

      global_search.search "'"
      global_search.find_option wp4.subject
      global_search.submit_in_global_scope
      table.expect_work_package_listed(wp4)
    end
  end

  describe "search hotkey" do
    it "opens and focuses the global search when you press the [s] hotkey" do
      visit home_path
      page.find("body").send_keys("s")
      expect(page).to have_css '[data-qa-search-open="1"]', wait: 10
    end
  end
end
