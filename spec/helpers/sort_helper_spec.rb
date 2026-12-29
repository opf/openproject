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

RSpec.describe SortHelper do
  describe "#sort_init/#sort_update/#sort_clause" do
    # Needed to mimic being included in a controller
    def controller_name; "foo"; end

    def action_name; "bar"; end

    before do
      sort_init "attr1", "desc"
    end

    context "with arrays" do
      before do
        sort_update(%w[attr1 attr2])
      end

      it "returns the first attr in descending order" do
        expect(sort_clause)
          .to eql "attr1 DESC"
      end
    end

    context "with hashes" do
      before do
        sort_update("attr1" => "table1.attr1", "attr2" => "table2.attr2")
      end

      it "returns the first attr in descending order with the table name prefixed" do
        expect(sort_clause)
          .to eql "table1.attr1 DESC"
      end
    end

    context "with hashes sorting by multiple values" do
      before do
        sort_update("attr1" => %w[table1.attr1 table1.attr2], "attr2" => "table2.attr2")
      end

      it "returns the first attr in descending order" do
        expect(sort_clause)
          .to eql "table1.attr1 DESC, table1.attr2 DESC"
      end
    end
  end

  describe "#sort_init/#sort_update/params/session" do
    # Needed to mimic being included in a controller
    def controller_name; "foo"; end

    def action_name; "bar"; end

    def params; { sort: sort_param }; end

    def session; @session ||= {}; end

    before do
      sort_init "attr1", "desc"
      sort_update("attr1" => %w[table1.attr1 table1.attr2], "attr2" => "table2.attr2")
    end

    context "with valid sort params" do
      let(:sort_param) { "attr1,attr2:desc" }

      it "persists the order in the session" do
        expect(session["foo_bar_sort"])
          .to eql "attr1,attr2:desc"
      end
    end

    context "with invalid sort key" do
      let(:sort_param) { "invalid_key" }

      it "keeps the default sort in the session" do
        expect(session["foo_bar_sort"])
          .to eql "attr1:desc"
      end
    end

    context "with invalid sort direction" do
      let(:sort_param) { "attr1:blubs,attr2" }

      it "falls back to the default sort order in the session" do
        expect(session["foo_bar_sort"])
          .to eql "attr1,attr2"
      end
    end
  end

  describe "#sort_header_tag" do
    subject(:output) do
      helper.sort_header_tag("id", **options)
    end

    let(:options) { {} }
    let(:sort_key) { "" }
    let(:sort_asc) { true }
    let(:sort_criteria) do
      instance_double(SortHelper::SortCriteria,
                      first_key: sort_key,
                      first_asc?: sort_asc,
                      to_param: "sort_criteria_params").as_null_object
    end
    let(:html) { Nokogiri::HTML(output) }
    let(:header) { html.at_css("th") }
    let(:link) { header.at_css("a") }

    before do
      # helper relies on this instance var
      @sort_criteria = sort_criteria

      # fake having called '/work_packages'
      allow(helper)
        .to receive(:url_options)
        .and_return(url_options.merge(controller: "work_packages", action: "index"))
    end

    it "renders a header named by its caption, with a link sorting by the column" do
      expect(header["aria-label"]).to eq("Id")
      expect(header["title"]).to eq('Sort by "Id"')
      expect(header["aria-sort"]).to be_nil
      expect(link["href"]).to eq("/work_packages?sort=sort_criteria_params")
      expect(link["title"]).to eq('Sort by "Id"')
      expect(link["rel"]).to eq("nofollow")
      expect(link["target"]).to eq("_top")
      expect(link.text.strip).to eq("Id")
    end

    context "when not sortable" do
      let(:options) { { sortable: false } }

      it "renders a plain header named by its caption, without a link or a sort title" do
        expect(header["aria-label"]).to eq("Id")
        expect(header["title"]).to be_nil
        expect(link).to be_nil
        expect(header.at_css(".table-header-cell--content").text.strip).to eq("Id")
      end

      context "without sort criteria, as in a table that cannot be sorted" do
        let(:sort_criteria) { nil }

        it "renders the plain header" do
          expect(header["aria-label"]).to eq("Id")
          expect(header["aria-sort"]).to be_nil
          expect(link).to be_nil
        end
      end
    end

    context "when sorting by the column" do
      let(:sort_key) { "id" }

      it "describes the ascending sort order" do
        expect(header["title"]).to eq('Ascending sorted by "Id"')
        expect(header["aria-sort"]).to eq("ascending")
      end
    end

    context "when sorting desc by the column" do
      let(:sort_key) { "id" }
      let(:sort_asc) { false }

      it "describes the descending sort order" do
        expect(header["title"]).to eq('Descending sorted by "Id"')
        expect(header["aria-sort"]).to eq("descending")
      end
    end

    describe "copying parameters" do
      before do
        controller.params = ActionController::Parameters.new(
          filters: "xyz",
          per_page: "42",
          expand: "nope",
          columns: "a,b,c",
          foo: "bar",
          bar: "baz",
          baz: "foo"
        )
      end

      context "when not given allowed parameters" do
        it "copies default ones to the link" do
          expect(link["href"])
            .to eq("/work_packages?columns=a%2Cb%2Cc&expand=nope&filters=xyz&per_page=42&sort=sort_criteria_params")
        end
      end

      context "when given allowed parameters" do
        let(:options) { { allowed_params: %w[foo baz lol] } }

        it "copies them to the link" do
          expect(link["href"]).to eq("/work_packages?baz=foo&foo=bar&sort=sort_criteria_params")
        end
      end
    end

    describe "passing data params" do
      let(:options) { { data: { "turbo-stream": true } } }

      it "includes the passed data param in the link" do
        expect(link["data-turbo-stream"]).to eq("true")
      end
    end
  end

  describe "#sort_header_with_action_menu" do
    let(:id_column) { Queries::Projects::Selects::Default.new "id" }
    let(:options) { { param: :json, sortable: true } }
    let(:sort_criteria) { SortHelper::SortCriteria.new }

    let(:action_menu) do
      # The resulting HTML is too big to assert in detail. We will only check some key parts to ensure it is
      # an action menu with the expected content.
      Nokogiri::HTML(output).at_css("th .table-header-cell--content action-menu")
    end

    subject(:output) do
      helper.sort_header_with_action_menu(id_column,
                                          %w[name id description], {}, **options)
    end

    before do
      # helper relies on this instance var
      @sort_criteria = sort_criteria

      # fake having called '/projects'
      allow(helper)
        .to receive(:url_options)
              .and_return(url_options.merge(controller: "projects", action: "index"))
    end

    it "renders an action-menu button as column header" do
      expect(action_menu.at_css("button#menu-id-button .Button-content .Button-label").text).to eq("Id")
    end

    it "wraps the caption in the element that shortens overflowing text" do
      expect(action_menu.at_css("button#menu-id-button .Button-label > .table-header-cell--caption").text).to eq("Id")
    end

    it "names the header cell by its caption and does not leak the sortable option as an attribute" do
      header = Nokogiri::HTML(output).at_css("th")

      expect(header["aria-label"]).to eq("Id")
      expect(header["sortable"]).to be_nil
      expect(header["aria-sort"]).to be_nil
    end

    it "marks the menu button as the header's action, so it fills the header" do
      expect(Nokogiri::HTML(output)).to have_css(
        "th.table-header-cell > .table-header-cell--content_no-padding button#menu-id-button.table-header-cell--action"
      )
    end

    it "does not render an icon by default" do
      expect(action_menu.at_css(".generic-table--action-menu-button .Button-leadingVisual")).to be_blank
    end

    it "shows sorting actions in the action-menu" do
      sort_desc = action_menu.at_css("action-list .ActionListItem a[data-test-selector='id-sort-desc']")
      expect(sort_desc.at_css(".ActionListItem-label").text.strip).to eq("Sort descending")
      expect(sort_desc["href"]).to eq("/projects?sortBy=%5B%5B%22id%22%2C%22desc%22%5D%5D")

      sort_asc = action_menu.at_css("action-list .ActionListItem a[data-test-selector='id-sort-asc']")
      expect(sort_asc.at_css(".ActionListItem-label").text.strip).to eq("Sort ascending")
      expect(sort_asc["href"]).to eq("/projects?sortBy=%5B%5B%22id%22%2C%22asc%22%5D%5D")
    end

    it "shows no sort direction in the column header" do
      expect(action_menu.at_css("button#menu-id-button")).to have_no_css(".table-header-cell--sort-indicator")
    end

    it "renders the sorting actions as unchecked radio items" do
      sort_items = action_menu.css("action-list .ActionListItem a[role='menuitemradio']")

      expect(sort_items.pluck("aria-checked")).to eq(%w[false false])
    end

    context "when the table is sorted by the column" do
      let(:menu_button) { action_menu.at_css("button#menu-id-button") }
      let(:sort_asc) { action_menu.at_css("action-list .ActionListItem a[data-test-selector='id-sort-asc']") }
      let(:sort_desc) { action_menu.at_css("action-list .ActionListItem a[data-test-selector='id-sort-desc']") }

      before do
        sort_criteria.available_criteria = { "id" => "id" }
        sort_criteria.from_param("id:#{direction}")
      end

      context "in ascending order" do
        let(:direction) { "asc" }

        it "marks the header as sorted ascending" do
          expect(Nokogiri::HTML(output).at_css("th")["aria-sort"]).to eq("ascending")
        end

        it "shows the ascending sort indicator in the column header" do
          expect(menu_button).to have_css(".table-header-cell--sort-indicator")
          expect(menu_button).to have_octicon(:"sort-asc")
        end

        it "checks the ascending sort action" do
          expect(sort_asc["aria-checked"]).to eq("true")
          expect(sort_desc["aria-checked"]).to eq("false")
        end
      end

      context "in descending order" do
        let(:direction) { "desc" }

        it "marks the header as sorted descending" do
          expect(Nokogiri::HTML(output).at_css("th")["aria-sort"]).to eq("descending")
        end

        it "shows the descending sort indicator in the column header" do
          expect(menu_button).to have_css(".table-header-cell--sort-indicator")
          expect(menu_button).to have_octicon(:"sort-desc")
        end

        it "checks the descending sort action" do
          expect(sort_desc["aria-checked"]).to eq("true")
          expect(sort_asc["aria-checked"]).to eq("false")
        end
      end
    end

    context "with a column that is not sortable" do
      let(:options) { { param: :json, sortable: false } }

      it "does not show the sorting actions in the action-menu" do
        expect(action_menu.at_css("action-list .ActionListItem a[data-test-selector='id-sort-desc']")).to be_nil

        expect(action_menu.at_css("action-list .ActionListItem a[data-test-selector='id-sort-asc']")).to be_nil
      end
    end

    it "shows an action to move columns left and right" do
      move_left = action_menu.at_css("action-list .ActionListItem a[data-test-selector='id-move-col-left']")
      expect(move_left.at_css(".ActionListItem-label").text.strip).to eq("Move column left")
      # The id column moved one place to the left and is now the first column instead of the second.
      expect(move_left["href"]).to eq("/projects?columns=id+name+description")

      move_right = action_menu.at_css("action-list .ActionListItem a[data-test-selector='id-move-col-right']")
      expect(move_right.at_css(".ActionListItem-label").text.strip).to eq("Move column right")
      # The id column moved one place to the right and is now the last one.
      expect(move_right["href"]).to eq("/projects?columns=name+description+id")
    end

    context "with the current column being the leftmost one" do
      subject(:output) do
        helper.sort_header_with_action_menu(id_column,
                                            %w[id name description], {}, **options)
      end

      it "does not offer a 'move left' option" do
        move_left = action_menu.at_css("action-list .ActionListItem a[data-test-selector='id-move-col-left']")
        expect(move_left).to be_nil

        # But it offers a 'move right' option
        move_right = action_menu.at_css("action-list .ActionListItem a[data-test-selector='id-move-col-right']")
        expect(move_right).not_to be_nil
      end
    end

    context "with the current column being the rightmost one" do
      subject(:output) do
        helper.sort_header_with_action_menu(id_column,
                                            %w[name description id], {}, **options)
      end

      it "does not offer a 'move right' option" do
        move_right = action_menu.at_css("action-list .ActionListItem a[data-test-selector='id-move-col-right']")
        expect(move_right).to be_nil

        # But it offers a 'move left' option
        move_left = action_menu.at_css("action-list .ActionListItem a[data-test-selector='id-move-col-left']")
        expect(move_left).not_to be_nil
      end
    end

    it "shows an action to add columns" do
      add_col = action_menu.at_css("action-list .ActionListItem a[data-test-selector='id-add-column']")
      expect(add_col.at_css(".ActionListItem-label").text.strip).to eq("Add columns")
      # Check that the 'ConfigureViewModal' is opened on link click. This is where adding columns happens.
      expect(add_col["href"]).to eq("/project_queries/configure_view_modal")
    end

    it "shows an action to remove a column" do
      remove_col = action_menu.at_css("action-list .ActionListItem a[data-test-selector='id-remove-column']")
      expect(remove_col.at_css(".ActionListItem-label").text.strip).to eq("Remove column")
      expect(remove_col).to have_octicon(:"x-circle")
      # The current column is removed from the columns-query:
      expect(remove_col["href"]).to eq("/projects?columns=name+description")
    end

    it "shows a 'filter by' action" do
      filter_by = action_menu.at_css("action-list .ActionListItem button[data-test-selector='id-filter-by']")
      expect(filter_by.at_css(".ActionListItem-label").text.strip).to eq("Filter by Id")
      # Check that the correct Stimulus controller with the correct data is referenced:
      expect(filter_by["data-action"]).to eq("table-action-menu#filterBy")
      expect(filter_by["data-filter-name"]).to eq("id")
    end

    context "with a filter mapping for the column" do
      subject(:output) do
        helper.sort_header_with_action_menu(id_column,
                                            %w[name id description], { "id" => "id_code" }, **options)
      end

      it "shows a 'filter by' action with the mapped filter" do
        filter_by = action_menu.at_css("action-list .ActionListItem button[data-test-selector='id-filter-by']")
        expect(filter_by.at_css(".ActionListItem-label").text.strip).to eq("Filter by Id")
        expect(filter_by["data-action"]).to eq("table-action-menu#filterBy")
        # With a column mapping, the filter name is changed accordingly:
        expect(filter_by["data-filter-name"]).to eq("id_code")
      end
    end

    context "with the filter mapping specifying there is no filter for the column" do
      subject(:output) do
        # With the filter name mapped to nil, we expect no filter action to be present.
        helper.sort_header_with_action_menu(id_column,
                                            %w[name id description], { "id" => nil }, **options)
      end

      it "does not show a 'filter by' action" do
        filter_by = action_menu.at_css("action-list .ActionListItem button[data-test-selector='id-filter-by']")
        expect(filter_by).to be_nil
      end
    end

    context "with a project phase column" do
      let(:project_phase_definition) { create(:project_phase_definition) }
      let(:life_cycle_column) { Queries::Projects::Selects::ProjectPhase.new("project_phase_#{project_phase_definition.id}") }

      let(:options) { { caption: project_phase_definition.name } }

      subject(:output) do
        # Not setting any filter column mappings here, so for other column types, this should use the default filter
        helper.sort_header_with_action_menu(life_cycle_column,
                                            %W[name project_phase_#{project_phase_definition.id}], {}, **options)
      end

      it "never offers a filter by action" do
        # But a life cycle column never offers a filter (until #59183 is implemented)
        filter_by = action_menu.at_css("action-list .ActionListItem button[data-test-selector='id-filter-by']")
        expect(filter_by).to be_nil
      end

      it "shows a commit icon in the header for gates" do
        icon = action_menu.at_css(".generic-table--action-menu-button .Button-leadingVisual .octicon-op-phase")
        expect(icon).to be_present

        header_text = action_menu.at_css(".generic-table--action-menu-button .Button-label").text.strip
        expect(header_text).to eq(life_cycle_column.caption)
      end
    end
  end
end
