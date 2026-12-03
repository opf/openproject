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

RSpec.describe WorkPackage::PDFExport::WorkPackageListToPdf do
  include Redmine::I18n
  include PDFExportSpecUtils

  shared_let(:type_task) { create(:type_task) }
  shared_let(:type_bug) { create(:type_bug) }
  shared_let(:list_custom_field) do
    create(:list_wp_custom_field,
           types: [type_task, type_bug],
           multi_value: true,
           possible_values: %w[Foo Bar])
  end
  shared_let(:text_custom_field_a) do
    create(:issue_custom_field, :text, types: [type_task, type_bug], name: "Notes A")
  end
  shared_let(:text_custom_field_b) do
    create(:issue_custom_field, :text, types: [type_task, type_bug], name: "Notes B")
  end
  shared_let(:link_custom_field) do
    create(:link_wp_custom_field, :link, types: [type_task, type_bug], name: "My Link")
  end
  shared_let(:custom_value_first) do
    create(:work_package_custom_value,
           custom_field: list_custom_field,
           value: list_custom_field.custom_options.first.id)
  end
  shared_let(:types) { [type_task, type_bug] }
  shared_let(:project) do
    create(:project,
           name: "Foo Bla. Report No. 4/2021 with/for Case 42",
           types:)
  end
  shared_let(:user) do
    create(:user,
           member_with_permissions: { project => %w[view_work_packages export_work_packages] })
  end
  shared_let(:export_time) { DateTime.new(2023, 6, 30, 23, 59) }
  shared_let(:export_date_formatted) { format_date(export_time) }
  shared_let(:work_package_parent) do
    create(:work_package,
           project:,
           type: type_task,
           subject: "Work package 1",
           story_points: 1,
           estimated_hours: 10,
           derived_estimated_hours: 20,
           remaining_hours: 7.5,
           derived_remaining_hours: 12.5,
           done_ratio: 25,
           derived_done_ratio: 38,
           description: "This is a description",
           text_custom_field_a.attribute_name => "Rich text 1.A",
           text_custom_field_b.attribute_name => "Rich text 1.B",
           list_custom_field.attribute_name => [
             list_custom_field.value_of("Foo"),
             list_custom_field.value_of("Bar")
           ],
           link_custom_field.attribute_name => "https://example.com")
  end
  shared_let(:work_package_child) do
    create(:work_package,
           project:,
           parent: work_package_parent,
           type: type_bug,
           subject: "Work package 2",
           estimated_hours: 10,
           remaining_hours: 5,
           done_ratio: 50,
           story_points: 2,
           description: "This is work package 2",
           text_custom_field_a.attribute_name => "Rich text 2.A",
           text_custom_field_b.attribute_name => "Rich text 2.B",
           list_custom_field.attribute_name => list_custom_field.value_of("Foo"),
           link_custom_field.attribute_name => "https://example.com")
  end
  let(:query_attributes) { {} }
  let!(:query) do
    build(:query, user:, project:, **query_attributes) do |q|
      q.column_names = column_names
      q.sort_criteria = [%w[id asc]]
    end
  end
  let(:column_titles) { column_names.map { |name| column_title(name) } }
  let(:options) { {} }
  let(:export) do
    login_as(user)
    described_class.new(query, options)
  end
  let(:export_pdf) do
    Timecop.freeze(export_time) do
      export.export!
    end
  end
  let(:column_names) { %W[id subject status story_points done_ratio #{link_custom_field.column_name}] }

  def work_packages_sum
    work_package_parent.story_points + work_package_child.story_points
  end

  def work_package_columns(work_package)
    [
      work_package.display_id.to_s,
      work_package.subject,
      work_package.status.name,
      work_package.story_points.to_s,
      work_package_done_ratio(work_package),
      "https://example.com"
    ]
  end

  def work_package_done_ratio(work_package)
    work_package.done_ratio == 25 ? "25% · Σ 38%" : "50%"
  end

  def work_package_details(work_package, index, ltfs = [])
    result = [
      "#{index}.", work_package.subject,
      column_title(:id), work_package.display_id.to_s,
      column_title(:status), work_package.status.name,
      column_title(:story_points), work_package.story_points.to_s,
      column_title(:done_ratio), work_package_done_ratio(work_package),
      "My Link", "https://example.com"
    ]
    ltfs.each do |ltf|
      case ltf
      when "description"
        result.push(label_title(:description), work_package.description)
      when text_custom_field_a.id
        result.push(*work_package_details_long_text(text_custom_field_a, work_package))
      when text_custom_field_b.id
        result.push(*work_package_details_long_text(text_custom_field_b, work_package))
      end
    end
    result
  end

  def work_package_details_long_text(field, work_package)
    [field.name, work_package.typed_custom_value_for(field)]
  end

  def cover_page_content
    [project.name, query.name, user.name, export_date_formatted]
  end

  def hide_attribute_on(name, hidden_work_package)
    checks = WorkPackage::Exports::Attributes.attribute_visibility_checks
    allow(checks).to receive(:[]).and_call_original
    allow(checks).to receive(:[]).with(name).and_return(->(wp) { wp != hidden_work_package })
  end

  def show
    cmd = "open -a Preview #{export_pdf.content.path}"
    `#{cmd}`
  end

  subject(:pdf_strings) do
    # Joining the results for comparison since word wrapping leads to a different array for the same content
    PDF::Inspector::Text.analyze(File.read(export_pdf.content.path)).strings.join(" ").squeeze(" ")
  end

  def pdf_eq_ignore_spacing(strings)
    expect(pdf.strings.join(" ")).to eq(strings.join(" "))
  end

  def pdf_strings_without_footers(nr_of_pages)
    result = pdf_strings
    nr_of_pages.times do |page|
      result = result.gsub([" #{page + 1}/#{nr_of_pages}", export_date_formatted, query.name].join(" "), "")
    end
    result
  end

  context "with a request for a PDF Table" do
    let(:options) { { pdf_export_type: "table" } }

    describe "with default settings" do
      it "contains correct data" do
        strings = pdf_strings_without_footers(1)
        expect(strings).to eq [
          query.name,
          *column_titles,
          *work_package_columns(work_package_parent),
          *work_package_columns(work_package_child)
        ].join(" ")
      end
    end

    describe "with a relation to a work package the user may not see" do
      let(:column_names) { %w[id subject parent] }
      let!(:invisible_parent) do
        create(:work_package,
               project: create(:project, types:, name: "Invisible project"),
               type: type_task,
               subject: "Invisible parent")
      end

      before { work_package_parent.update!(parent: invisible_parent) }

      it "leaves the cell blank" do
        strings = pdf_strings_without_footers(1)
        expect(strings).to eq [
          query.name,
          *column_titles,
          work_package_parent.display_id.to_s, work_package_parent.subject,
          work_package_child.display_id.to_s, work_package_child.subject, work_package_parent.to_s
        ].join(" ")
      end
    end

    describe "with a summable attribute hidden on one work package" do
      let(:query_attributes) { { display_sums: true } }

      before { hide_attribute_on(:story_points, work_package_child) }

      it "blanks the cell and the sum it would disclose" do
        strings = pdf_strings_without_footers(1)
        expect(strings).to include([I18n.t("js.label_sum"), "38%"].join(" "))
      end
    end

    describe "grouped" do
      let(:query_attributes) { { group_by: "type" } }

      it "contains correct data" do
        strings = pdf_strings_without_footers(1)
        expect(strings).to eq [
          query.name,
          work_package_parent.type.name,
          *column_titles,
          *work_package_columns(work_package_parent),
          work_package_child.type.name,
          *column_titles,
          *work_package_columns(work_package_child)
        ].join(" ")
      end

      context "when grouped by project phase column (regression #65740)" do
        let(:user) { create(:admin) }
        let!(:project_phase_with_gates) do
          create(:project_phase, :with_gated_definition, project:)
        end
        let!(:project_phase) do
          create(:project_phase, project:)
        end
        let(:query_attributes) { { group_by: "project_phase" } }
        let(:column_names) { %w[id subject project_phase] }

        before do
          work_package_parent.update!(project_phase_definition_id: project_phase_with_gates.definition.id)
          work_package_child.update!(project_phase_definition_id: project_phase.definition.id)
        end

        it "contains correct data" do
          expected_pdf_strings = [
            query.name,

            project_phase_with_gates.name,
            *column_titles - ["Project phase"],
            work_package_parent.display_id.to_s,
            work_package_parent.subject,

            project_phase.name,
            *column_titles - ["Project phase"],
            work_package_child.display_id.to_s,
            work_package_child.subject
          ]
          strings = pdf_strings_without_footers(1)
          expect(strings).to eq(expected_pdf_strings.join(" "))
        end
      end

      context "when grouped by version", with_settings: { work_package_multiple_versions: false } do
        let!(:version_two) { create(:version, project:, name: "2.0") }
        let!(:version_one) { create(:version, project:, name: "1.0") }
        let(:query_attributes) { { group_by: "version" } }

        before do
          create(:work_package_version, work_package: work_package_parent, version: version_two)
          create(:work_package_version, work_package: work_package_parent, version: version_one)
          create(:work_package_version, work_package: work_package_child, version: version_one)
        end

        it "groups each work package under its lowest-id target version" do
          strings = pdf_strings_without_footers(1)
          expect(strings).to eq [
            query.name,
            version_one.name,
            *column_titles,
            *work_package_columns(work_package_child),
            version_two.name,
            *column_titles,
            *work_package_columns(work_package_parent)
          ].join(" ")
        end
      end

      context "when grouped by target versions", with_settings: { work_package_multiple_versions: true } do
        let!(:version_two) { create(:version, project:, name: "2.0") }
        let!(:version_one) { create(:version, project:, name: "1.0") }
        let(:query_attributes) { { group_by: "target_versions" } }

        before do
          [work_package_parent, work_package_child].each do |work_package|
            create(:work_package_version, work_package:, version: version_two)
            create(:work_package_version, work_package:, version: version_one)
          end
        end

        it "writes work packages sharing the same target versions into a single group" do
          strings = pdf_strings_without_footers(1)
          expect(strings).to eq [
            query.name,
            "2.0, 1.0",
            *column_titles,
            *work_package_columns(work_package_parent),
            *work_package_columns(work_package_child)
          ].join(" ")
        end

        context "with sums" do
          let(:query_attributes) { { group_by: "target_versions", display_sums: true } }

          it "writes the group sums although the versions are ordered by name in the sums" do
            strings = pdf_strings_without_footers(1)
            expect(strings).to eq [
              query.name,
              "2.0, 1.0",
              *column_titles,
              *work_package_columns(work_package_parent),
              *work_package_columns(work_package_child),
              I18n.t("js.label_sum"), work_packages_sum.to_s, "38%"
            ].join(" ")
          end
        end
      end
    end

    describe "grouped with sums" do
      let(:query_attributes) { { group_by: "type", display_sums: true } }

      it "contains correct data" do
        strings = pdf_strings_without_footers(1)
        expect(strings).to eq [
          query.name,
          work_package_parent.type.name,
          *column_titles,
          *work_package_columns(work_package_parent),
          I18n.t("js.label_sum"), work_package_parent.story_points.to_s, "25%",
          work_package_child.type.name,
          *column_titles,
          *work_package_columns(work_package_child),
          I18n.t("js.label_sum"), work_package_child.story_points.to_s, "50%",
        ].join(" ")
      end
    end

    describe "grouped by a custom field with sums" do
      let(:query_attributes) { { group_by: list_custom_field.column_name, display_sums: true } }

      it "contains correct data" do
        strings = pdf_strings_without_footers(1)
        expect(strings).to eq [
          query.name,
          "Foo",
          *column_titles,
          *work_package_columns(work_package_child),
          I18n.t("js.label_sum"), work_package_child.story_points.to_s, "50%",
          "Foo, Bar",
          *column_titles,
          *work_package_columns(work_package_parent),
          I18n.t("js.label_sum"), work_package_parent.story_points.to_s, "25%"
        ].join(" ")
      end
    end

    describe "grouped by a hierarchy custom field", with_ee: %i[custom_field_hierarchies] do
      let!(:hierarchy_custom_field) do
        create(:hierarchy_wp_custom_field, name: "Location", types: [type_task, type_bug])
      end
      let!(:hierarchy_items) do
        %w[Berlin Lisbon].map do |label|
          create(:hierarchy_item, parent: hierarchy_custom_field.hierarchy_root, label:)
        end
      end

      before do
        work_package_parent.update!(hierarchy_custom_field.attribute_name => hierarchy_items.first.id.to_s)
        work_package_child.update!(hierarchy_custom_field.attribute_name => hierarchy_items.last.id.to_s)
      end

      context "with sums" do
        let(:query_attributes) { { group_by: hierarchy_custom_field.column_name, display_sums: true } }

        it "contains correct data" do
          strings = pdf_strings_without_footers(1)
          expect(strings).to eq [
            query.name,
            "Berlin",
            *column_titles,
            *work_package_columns(work_package_parent),
            I18n.t("js.label_sum"), work_package_parent.story_points.to_s, "25%",
            "Lisbon",
            *column_titles,
            *work_package_columns(work_package_child),
            I18n.t("js.label_sum"), work_package_child.story_points.to_s, "50%"
          ].join(" ")
        end
      end

      context "without sums" do
        let(:query_attributes) { { group_by: hierarchy_custom_field.column_name, display_sums: false } }

        it "contains correct data" do
          strings = pdf_strings_without_footers(1)
          expect(strings).to eq [
            query.name,
            "Berlin",
            *column_titles,
            *work_package_columns(work_package_parent),
            "Lisbon",
            *column_titles,
            *work_package_columns(work_package_child)
          ].join(" ")
        end
      end
    end

    describe "grouped by a weighted item list custom field with sums", with_ee: %i[weighted_item_lists] do
      let!(:weighted_item_list_custom_field) do
        create(:weighted_item_list_wp_custom_field, name: "Risk", types: [type_task, type_bug])
      end
      let!(:low) { create(:hierarchy_item, parent: weighted_item_list_custom_field.hierarchy_root, label: "Low", weight: 1) }
      let!(:high) { create(:hierarchy_item, parent: weighted_item_list_custom_field.hierarchy_root, label: "High", weight: 5) }

      let(:query_attributes) { { group_by: weighted_item_list_custom_field.column_name, display_sums: true } }

      before do
        work_package_parent.update!(weighted_item_list_custom_field.attribute_name => low.id.to_s)
        work_package_child.update!(weighted_item_list_custom_field.attribute_name => high.id.to_s)
      end

      it "contains correct data" do
        strings = pdf_strings_without_footers(1)
        expect(strings).to eq [
          query.name,
          "Low (1)",
          *column_titles,
          *work_package_columns(work_package_parent),
          I18n.t("js.label_sum"), work_package_parent.story_points.to_s, "25%",
          "High (5)",
          *column_titles,
          *work_package_columns(work_package_child),
          I18n.t("js.label_sum"), work_package_child.story_points.to_s, "50%"
        ].join(" ")
      end
    end

    describe "grouped by a user custom field with sums" do
      let!(:user_custom_field) { create(:user_wp_custom_field, name: "Reviewer", types: [type_task, type_bug]) }

      let(:query_attributes) { { group_by: user_custom_field.column_name, display_sums: true } }

      before do
        create(:work_package_custom_value, custom_field: user_custom_field, customized: work_package_parent, value: user.id)
      end

      it "contains correct data" do
        strings = pdf_strings_without_footers(1)
        expect(strings).to eq [
          query.name,
          user.name,
          *column_titles,
          *work_package_columns(work_package_parent),
          I18n.t("js.label_sum"), work_package_parent.story_points.to_s, "25%",
          I18n.t(:label_none_parentheses),
          *column_titles,
          *work_package_columns(work_package_child),
          I18n.t("js.label_sum"), work_package_child.story_points.to_s, "50%"
        ].join(" ")
      end
    end

    describe "grouped by a multi version custom field with sums" do
      let!(:version) { create(:version, project:, name: "Release 1") }
      let!(:multi_version_custom_field) do
        create(:multi_version_wp_custom_field, name: "Releases", types: [type_task, type_bug])
      end

      let(:query_attributes) { { group_by: multi_version_custom_field.column_name, display_sums: true } }

      before do
        create(:work_package_custom_value, custom_field: multi_version_custom_field, customized: work_package_parent,
                                           value: version.id)
      end

      it "contains correct data" do
        strings = pdf_strings_without_footers(1)
        expect(strings).to eq [
          query.name,
          "Release 1",
          *column_titles,
          *work_package_columns(work_package_parent),
          I18n.t("js.label_sum"), work_package_parent.story_points.to_s, "25%",
          *column_titles,
          *work_package_columns(work_package_child),
          I18n.t("js.label_sum"), work_package_child.story_points.to_s, "50%"
        ].join(" ")
      end
    end

    describe "grouped by a datetime custom field with sums" do
      let!(:datetime_custom_field) do
        create(:wp_custom_field, :datetime, name: "Kickoff", types: [type_task, type_bug])
      end
      let(:kickoff) { "2026-12-03T08:00:00Z" }

      let(:query_attributes) { { group_by: datetime_custom_field.column_name, display_sums: true } }

      before do
        create(:work_package_custom_value, custom_field: datetime_custom_field, customized: work_package_parent, value: kickoff)
      end

      it "contains correct data" do
        strings = pdf_strings_without_footers(1)
        expect(strings).to eq [
          query.name,
          format_time(Time.zone.parse(kickoff)),
          *column_titles,
          *work_package_columns(work_package_parent),
          I18n.t("js.label_sum"), work_package_parent.story_points.to_s, "25%",
          I18n.t(:label_none_parentheses),
          *column_titles,
          *work_package_columns(work_package_child),
          I18n.t("js.label_sum"), work_package_child.story_points.to_s, "50%"
        ].join(" ")
      end
    end

    describe "grouped by a multi value hierarchy custom field with sums", with_ee: %i[custom_field_hierarchies] do
      let!(:multi_hierarchy_custom_field) do
        create(:multi_hierarchy_wp_custom_field, name: "Locations", types: [type_task, type_bug])
      end
      let!(:multi_hierarchy_items) do
        %w[Berlin Lisbon].map do |label|
          create(:hierarchy_item, parent: multi_hierarchy_custom_field.hierarchy_root, label:)
        end
      end

      let(:query_attributes) { { group_by: multi_hierarchy_custom_field.column_name, display_sums: true } }

      before do
        work_package_parent.update!(
          multi_hierarchy_custom_field.attribute_name => multi_hierarchy_items.map { |item| item.id.to_s }
        )
        work_package_child.update!(
          multi_hierarchy_custom_field.attribute_name => [multi_hierarchy_items.first.id.to_s]
        )
      end

      it "contains correct data" do
        strings = pdf_strings_without_footers(1)
        expect(strings).to eq [
          query.name,
          "Berlin",
          *column_titles,
          *work_package_columns(work_package_child),
          I18n.t("js.label_sum"), work_package_child.story_points.to_s, "50%",
          "Berlin, Lisbon",
          *column_titles,
          *work_package_columns(work_package_parent),
          I18n.t("js.label_sum"), work_package_parent.story_points.to_s, "25%"
        ].join(" ")
      end
    end
  end

  context "with a request for a PDF Report" do
    let(:options) do
      { pdf_export_type: "report", long_text_fields: "description #{text_custom_field_a.id} #{text_custom_field_b.id}" }
    end
    let(:long_text_fields) { ["description", text_custom_field_a.id, text_custom_field_b.id] }

    describe "with default settings" do
      it "contains correct data" do
        strings = pdf_strings_without_footers(2)
        expect(strings).to eq [
          *cover_page_content,
          query.name,
          "1.", "2", work_package_parent.subject,
          "2.", "2", work_package_child.subject,
          *work_package_details(work_package_parent, "1", long_text_fields),
          *work_package_details(work_package_child, "2", long_text_fields)
        ].join(" ")
      end
    end

    describe "with hyphenation" do
      let(:options) do
        { pdf_export_type: "report", long_text_fields: "description", hyphenation: "1", hyphenation_language: }
      end

      before { allow(Hyphen).to receive(:new).and_call_original }

      context "with a supported language" do
        let(:hyphenation_language) { "de" }

        it "hyphenates with that language" do
          export_pdf
          expect(Hyphen).to have_received(:new).with("de", true).at_least(:once)
        end
      end

      context "with an unsupported language" do
        let(:hyphenation_language) { "not-a-language" }

        it "exports without hyphenation" do
          export_pdf
          expect(Hyphen).not_to have_received(:new)
        end
      end
    end

    describe "with no long text fields" do
      let(:options) { { pdf_export_type: "report", long_text_fields: "" } }
      let(:long_text_fields) { [] }

      it "contains correct data" do
        strings = pdf_strings_without_footers(2)
        expect(strings).to eq [
          *cover_page_content,
          query.name,
          "1.", "2", work_package_parent.subject,
          "2.", "2", work_package_child.subject,
          *work_package_details(work_package_parent, "1", long_text_fields),
          *work_package_details(work_package_child, "2", long_text_fields)
        ].join(" ")
      end
    end

    describe "with reordered long text fields" do
      let(:options) { { pdf_export_type: "report", long_text_fields: "#{text_custom_field_a.id} description" } }
      let(:long_text_fields) { [text_custom_field_a.id, "description"] }

      it "contains correct data" do
        strings = pdf_strings_without_footers(2)
        expect(strings).to eq [
          *cover_page_content,
          query.name,
          "1.", "2", work_package_parent.subject,
          "2.", "2", work_package_child.subject,
          *work_package_details(work_package_parent, "1", long_text_fields),
          *work_package_details(work_package_child, "2", long_text_fields)
        ].join(" ")
      end
    end

    describe "with hierarchies" do
      let(:query_attributes) { { show_hierarchies: true } }

      it "contains correct data" do
        strings = pdf_strings_without_footers(2)
        expect(strings).to eq [
          *cover_page_content,
          query.name,
          "1.", "2", work_package_parent.subject,
          "1.1.", "2", work_package_child.subject,
          *work_package_details(work_package_parent, "1", long_text_fields),
          *work_package_details(work_package_child, "1.1", long_text_fields)
        ].join(" ")
      end
    end

    describe "with sums" do
      let(:query_attributes) { { display_sums: true } }

      it "contains correct data" do
        strings = pdf_strings_without_footers(3)
        expect(strings).to eq [
          *cover_page_content,
          query.name,
          "1.", "2", work_package_parent.subject,
          "2.", "2", work_package_child.subject,
          I18n.t("js.work_packages.tabs.overview"),
          column_title(:story_points),
          column_title(:done_ratio),
          I18n.t("js.label_sum"), work_packages_sum.to_s, "38%",
          *work_package_details(work_package_parent, "1", long_text_fields),
          *work_package_details(work_package_child, "2", long_text_fields),
        ].join(" ")
      end
    end

    describe "with sums hidden on one work package" do
      let(:query_attributes) { { display_sums: true } }

      before { hide_attribute_on(:story_points, work_package_child) }

      it "blanks the entry in the overview table" do
        strings = pdf_strings_without_footers(3)
        expect(strings).to include([
          I18n.t("js.work_packages.tabs.overview"),
          column_title(:story_points),
          column_title(:done_ratio),
          I18n.t("js.label_sum"), "38%"
        ].join(" "))
      end
    end

    describe "grouped" do
      let(:long_text_fields) { [] }
      let(:options) { { pdf_export_type: "report", long_text_fields: "" } }

      describe "by type with sums" do
        let(:query_attributes) { { display_sums: true, group_by: "type" } }

        it "contains correct data" do
          strings = pdf_strings_without_footers(2)
          expect(strings).to eq [
            *cover_page_content,
            query.name,
            "1.", "2", work_package_parent.subject,
            "2.", "2", work_package_child.subject,
            I18n.t("js.work_packages.tabs.overview"),
            column_title(:type), column_title(:story_points), column_title(:done_ratio),
            work_package_parent.type.name, work_package_parent.story_points.to_s, "25%",
            work_package_child.type.name, work_package_child.story_points.to_s, "50%",
            I18n.t("js.label_sum"), work_packages_sum.to_s, "38%",
            *work_package_details(work_package_parent, "1", long_text_fields),
            *work_package_details(work_package_child, "2", long_text_fields)
          ].join(" ")
        end
      end

      describe "by a custom field with sums" do
        let(:query_attributes) { { display_sums: true, group_by: list_custom_field.column_name } }

        it "contains correct data" do
          expect(pdf_strings).to eq [
            *cover_page_content,
            query.name,
            "1.", "2", work_package_child.subject,
            "2.", "2", work_package_parent.subject,
            "1/2", export_date_formatted, query.name,
            I18n.t("js.work_packages.tabs.overview"),
            list_custom_field.name, column_title(:story_points), column_title(:done_ratio),

            "Foo", work_package_child.story_points.to_s, "50%",
            "Foo, Bar", work_package_parent.story_points.to_s, "25%",
            I18n.t("js.label_sum"), work_packages_sum.to_s, "38%",

            *work_package_details(work_package_child, "1", long_text_fields),
            *work_package_details(work_package_parent, "2", long_text_fields),
            "2/2", export_date_formatted, query.name
          ].join(" ")
        end
      end
    end
  end

  context "with a request for a PDF Report with relation columns" do
    let(:options) { { pdf_export_type: "report", long_text_fields: "" } }
    let(:relation_table_headers) do
      %i[id type subject status start_date due_date].map { |name| column_title(name) }
    end

    def relation_table_row(work_package)
      [
        work_package.display_id.to_s,
        work_package.type.name,
        work_package.subject,
        work_package.status.name
      ]
    end

    def detail_attributes(work_package, index)
      [
        "#{index}.", work_package.subject,
        column_title(:id), work_package.display_id.to_s,
        column_title(:status), work_package.status.name
      ]
    end

    describe "with relation_child column" do
      let(:column_names) { %w[id subject status relation_child] }

      it "contains children table for parent work package" do
        strings = pdf_strings_without_footers(2)
        expect(strings).to eq [
          *cover_page_content,
          query.name,
          "1.", "2", work_package_parent.subject,
          "2.", "2", work_package_child.subject,
          *detail_attributes(work_package_parent, "1"),
          I18n.t(:"js.relation_labels.children"),
          *relation_table_headers,
          *relation_table_row(work_package_child),
          *detail_attributes(work_package_child, "2")
        ].join(" ")
      end
    end

    describe "with relation_of_type column" do
      let(:work_package_related) do
        create(:work_package,
               project:,
               type: type_task,
               subject: "Work package 3")
      end
      let!(:relation) do
        create(:relation,
               from: work_package_parent,
               to: work_package_related,
               relation_type: Relation::TYPE_RELATES)
      end
      let(:column_names) { %w[id subject status relations_of_type_relates] }
      let(:relates_caption) do
        I18n.t(:"activerecord.attributes.query.relations_of_type_column",
               type: I18n.t(:label_relates_to).capitalize)
      end

      it "contains related work packages table" do
        strings = pdf_strings_without_footers(2)
        expect(strings).to eq [
          *cover_page_content,
          query.name,
          "1.", "2", work_package_parent.subject,
          "2.", "2", work_package_child.subject,
          "3.", "2", work_package_related.subject,
          *detail_attributes(work_package_parent, "1"),
          relates_caption,
          *relation_table_headers,
          *relation_table_row(work_package_related),
          *detail_attributes(work_package_child, "2"),
          *detail_attributes(work_package_related, "3"),
          relates_caption,
          *relation_table_headers,
          *relation_table_row(work_package_parent)
        ].join(" ")
      end
    end

    describe "with relation_to_type column" do
      let(:work_package_related) do
        create(:work_package,
               project:,
               type: type_bug,
               subject: "Work package 3")
      end
      let!(:relation) do
        create(:relation,
               from: work_package_parent,
               to: work_package_related,
               relation_type: Relation::TYPE_RELATES)
      end
      let(:column_names) { %W[id subject status relations_to_type_#{type_bug.id}] }
      let(:to_type_caption) do
        I18n.t(:"activerecord.attributes.query.relations_to_type_column",
               type: type_bug.name)
      end

      it "contains related work packages of the specified type" do
        strings = pdf_strings_without_footers(2)
        expect(strings).to eq [
          *cover_page_content,
          query.name,
          "1.", "2", work_package_parent.subject,
          "2.", "2", work_package_child.subject,
          "3.", "2", work_package_related.subject,
          *detail_attributes(work_package_parent, "1"),
          to_type_caption,
          *relation_table_headers,
          *relation_table_row(work_package_related),
          *detail_attributes(work_package_child, "2"),
          *detail_attributes(work_package_related, "3")
        ].join(" ")
      end
    end
  end

  describe "timezone handling" do
    let(:options) { { pdf_export_type: "table" } }
    let(:column_names) { %w[id subject] }

    context "when user has a timezone different from UTC" do
      let(:user) do
        create(:user,
               preferences: { "time_zone" => "America/Los_Angeles" },
               member_with_permissions: { project => %w[view_work_packages export_work_packages] })
      end
      # This is 2023-07-01 00:59 UTC, which should be 2023-06-30 17:59 in America/Los_Angeles (UTC-7 during PDT)
      let(:export_time) { DateTime.new(2023, 7, 1, 0, 59, 0, "+00:00") }

      it "uses user's timezone for title_datetime in filename" do
        login_as(user)
        exporter = described_class.new(query, options)
        Timecop.freeze(export_time) do
          # title_datetime should be in user's timezone: 2023-06-30_17-59
          expect(exporter.send(:title_datetime)).to eq("2023-06-30_17-59")
        end
      end

      it "uses user's timezone for footer_date" do
        login_as(user)
        exporter = described_class.new(query, options)
        Timecop.freeze(export_time) do
          # footer_date should show June 30, 2023 (user's local date)
          user_date = format_date(export_time.in_time_zone(user.time_zone))
          expect(exporter.send(:footer_date)).to eq(user_date)
        end
      end

      it "uses user's timezone for export_datetime" do
        login_as(user)
        exporter = described_class.new(query, options)
        Timecop.freeze(export_time) do
          export_datetime = exporter.send(:export_datetime)
          # Should be in user's timezone
          expect(export_datetime.zone).to eq("PDT") # Pacific Daylight Time
          expect(export_datetime.year).to eq(2023)
          expect(export_datetime.month).to eq(6)
          expect(export_datetime.day).to eq(30)
          expect(export_datetime.hour).to eq(17)
          expect(export_datetime.min).to eq(59)
        end
      end
    end

    context "when user has UTC timezone" do
      let(:user) do
        create(:user,
               preferences: { "time_zone" => "Etc/UTC" },
               member_with_permissions: { project => %w[view_work_packages export_work_packages] })
      end
      let(:export_time) { DateTime.new(2023, 6, 30, 23, 59, 0, "+00:00") }

      it "uses UTC for title_datetime" do
        login_as(user)
        exporter = described_class.new(query, options)
        Timecop.freeze(export_time) do
          expect(exporter.send(:title_datetime)).to eq("2023-06-30_23-59")
        end
      end
    end

    context "when user has positive offset timezone" do
      let(:user) do
        create(:user,
               preferences: { "time_zone" => "Asia/Tokyo" },
               member_with_permissions: { project => %w[view_work_packages export_work_packages] })
      end
      # This is 2023-06-30 15:59 UTC, which should be 2023-07-01 00:59 in Tokyo (UTC+9)
      let(:export_time) { DateTime.new(2023, 6, 30, 15, 59, 0, "+00:00") }

      it "uses user's timezone and crosses day boundary correctly" do
        login_as(user)
        exporter = described_class.new(query, options)
        Timecop.freeze(export_time) do
          # Should show July 1st in Tokyo timezone
          expect(exporter.send(:title_datetime)).to eq("2023-07-01_00-59")
          user_date = format_date(export_time.in_time_zone(user.time_zone))
          expect(exporter.send(:footer_date)).to eq(user_date)
        end
      end
    end
  end
end
