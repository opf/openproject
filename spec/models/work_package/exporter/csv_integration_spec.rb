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

RSpec.describe WorkPackage::Exports::CSV, "integration" do
  before do
    login_as user
  end

  shared_let(:project) { create(:project) }
  shared_let(:options) { { show_descriptions: true } }
  shared_let(:type_a) { create(:type, name: "Type A") }
  shared_let(:type_b) { create(:type, name: "Type B") }
  shared_let(:user) do
    create(:user,
           member_with_permissions: { project => %i(view_work_packages) })
  end

  before_all do
    set_factory_default(:user, user)
  end

  let(:instance) do
    described_class.new(query, options)
  end

  def byte_order_mark
    "\uFEFF"
  end

  context "when the query is default" do
    let(:query) do
      create(:query, project:, user:, column_names: %i(type subject assigned_to updated_at estimated_hours))
    end

    ##
    # When Ruby tries to join the following work package's subject encoded in ISO-8859-1
    # and its description encoded in UTF-8 it will result in a CompatibilityError.
    # This would not happen if the description contained only letters covered by
    # ISO-8859-1. Since this can happen, though, it is more sensible to encode everything
    # in UTF-8 which gets rid of this problem altogether.
    shared_let(:work_package) do
      create(
        :work_package,
        subject: "Ruby encodes ß as '\\xDF' in ISO-8859-1.",
        description: "\u2022 requires unicode.",
        assigned_to: user,
        estimated_hours: 10.0,
        derived_estimated_hours: 15.0,
        type: type_a,
        project:
      )
    end

    subject(:header_value_pairs) do
      data = CSV.parse instance.export!.content
      headers, values = data
      headers.zip(values)
    end

    context "when description is included" do
      it "performs a successful export with description column" do
        expect(header_value_pairs).to eq [
          ["#{byte_order_mark}Type", work_package.type.name],
          ["Subject", work_package.subject],
          ["Assignee", user.name],
          ["Updated on", work_package.updated_at.in_time_zone(user.time_zone).strftime("%m/%d/%Y %I:%M %p")],
          ["Work", "10.0"],
          ["Total work", "15.0"],
          ["Description", work_package.description]
        ]
      end
    end

    context "when description is not included" do
      let(:options) { { show_descriptions: false } }

      it "performs a successful export without description column" do
        expect(header_value_pairs).to eq [
          ["#{byte_order_mark}Type", work_package.type.name],
          ["Subject", work_package.subject],
          ["Assignee", user.name],
          ["Updated on", work_package.updated_at.in_time_zone(user.time_zone).strftime("%m/%d/%Y %I:%M %p")],
          ["Work", "10.0"],
          ["Total work", "15.0"]
        ]
      end
    end

    context "with a formula-injection payload in user-controlled fields",
            with_settings: { csv_escape_formulas: true } do
      shared_let(:work_package) do
        create(:work_package,
               subject: "=1+1",
               description: '=HYPERLINK("https://example.com","x")',
               type: type_a,
               project:)
      end

      it "escapes the formula cell by prepending a single quote" do
        pairs = header_value_pairs.to_h

        expect(pairs["Subject"]).to eq("'=1+1")
        expect(pairs["Description"]).to eq(%('=HYPERLINK("https://example.com","x")))
      end
    end
  end

  context "with semantic work package identifiers",
          with_settings: { work_packages_identifier: "semantic" } do
    let(:semantic_project) do
      create(:project,
             identifier: "CSVPROJ",
             member_with_permissions: { user => %i[view_work_packages] })
    end
    let!(:work_package) { create(:work_package, project: semantic_project) }
    let(:options) { {} }
    let(:query) do
      create(:query, project: semantic_project, user:, column_names: %i(id subject))
    end

    it "exports the semantic identifier in the ID column" do
      headers, values = CSV.parse instance.export!.content
      pairs = headers.zip(values).to_h

      expect(work_package.identifier).to match(/\ACSVPROJ-\d+\z/)
      # the leading ID header is downcased by the exporter to avoid SYLK detection
      expect(pairs["#{byte_order_mark}id"]).to eq work_package.identifier
      expect(pairs["Subject"]).to eq work_package.subject
    end
  end

  context "with the target versions column",
          with_settings: { work_package_multiple_versions: true } do
    let(:version_one) { create(:version, project:, name: "1.0") }
    let(:version_two) { create(:version, project:, name: "2.0") }
    let!(:work_package) do
      create(:work_package, project:, type: type_a).tap do |wp|
        wp.target_version_ids_replacements = [version_one.id, version_two.id]
        wp.save!
      end
    end
    let(:options) { {} }
    let(:query) do
      create(:query, project:, user:, column_names: %i(subject target_versions))
    end

    it "exports the joined target version names" do
      headers, values = CSV.parse instance.export!.content
      pairs = headers.zip(values).to_h

      # the association carries no order, so compare the cell as a set
      expect(pairs["Target versions"].split("; ")).to match_array %w[1.0 2.0]
    end

    it "preloads target versions so cell rendering does not query per row" do
      loaded = instance.work_packages.to_a

      expect { loaded.each { it.target_versions.map(&:name) } }.to have_a_query_limit(0)
    end
  end

  context "with the categories column",
          with_flag: { work_package_multiple_categories: true },
          with_settings: { work_package_multiple_categories: true } do
    let(:backend) { create(:category, project:, name: "Backend") }
    let(:frontend) { create(:category, project:, name: "Frontend") }
    let!(:work_package) do
      create(:work_package, project:, type: type_a).tap do |wp|
        wp.category_ids_replacements = [backend.id, frontend.id]
        wp.save!
      end
    end
    let(:options) { {} }
    let(:query) do
      create(:query, project:, user:, column_names: %i(subject categories))
    end

    it "exports the joined category names" do
      headers, values = CSV.parse instance.export!.content
      pairs = headers.zip(values).to_h

      expect(pairs["Categories"]).to eq "Backend; Frontend"
    end
  end

  context "with the deprecated version column (multiple versions feature off)",
          with_settings: { work_package_multiple_versions: false } do
    let(:version_one) { create(:version, project:, name: "1.0") }
    let!(:work_package) do
      create(:work_package, project:, type: type_a, version: version_one)
    end
    let(:options) { {} }
    let(:query) do
      create(:query, project:, user:, column_names: %i(subject version))
    end

    it "exports the version name from the target_versions data" do
      headers, values = CSV.parse instance.export!.content
      pairs = headers.zip(values).to_h

      expect(pairs["Version"]).to eq "1.0"
    end
  end

  context "when no displayed column has a backing association" do
    let!(:work_package) { create(:work_package, project:, type: type_a, subject: "No associations") }
    let(:query) do
      create(:query, project:, user:, column_names: %i(subject start_date))
    end

    it "exports successfully with an empty preload list" do
      headers, values = CSV.parse instance.export!.content

      expect(headers.first).to eq "#{byte_order_mark}Subject"
      expect(values.first).to eq "No associations"
    end
  end

  context "with a historic query containing a work package that is currently invisible",
          with_ee: %i[baseline_comparison] do
    let(:private_project) { create(:project) }
    let(:historic_time) { 2.days.ago }
    let(:move_time) { 1.day.ago }
    let!(:work_package) do
      create(
        :work_package,
        project: private_project,
        subject: "Private subject",
        description: "Private description",
        journals: {
          historic_time => {
            project_id: project.id,
            subject: "Historic subject",
            description: "Historic description"
          },
          move_time => {
            project_id: private_project.id,
            subject: "Private subject",
            description: "Private description"
          }
        }
      )
    end
    let(:query) do
      create(:query, project: nil, user:, column_names: %i(id project subject)).tap do |query|
        query.timestamps = timestamps
        query.save!(validate: false)
      end
    end

    context "when exporting the historic state" do
      let(:timestamps) { [Timestamp.new(historic_time + 1.hour)] }

      it "does not export the currently invisible work package" do
        _headers, *rows = CSV.parse(instance.export!.content)

        expect(rows).to be_empty
      end
    end

    context "when exporting a baseline whose final state is currently invisible" do
      let(:timestamps) { [Timestamp.new(historic_time + 1.hour), Timestamp.now] }

      it "does not export the currently invisible work package" do
        _headers, *rows = CSV.parse(instance.export!.content)

        expect(rows).to be_empty
      end
    end
  end

  context "with typed columns" do
    let(:options) { { show_descriptions: false } }
    let(:query) do
      create(:query, project:, user:, column_names: %i(start_date done_ratio estimated_hours))
    end

    shared_let(:work_package) do
      create(:work_package,
             project:,
             type: type_a,
             start_date: Date.new(2026, 8, 24),
             done_ratio: 25,
             estimated_hours: 10.0)
    end

    subject(:header_value_pairs) do
      headers, values = CSV.parse instance.export!.content
      headers.zip(values)
    end

    it "keeps rendering formatted strings" do
      expect(header_value_pairs).to eq [
        ["#{byte_order_mark}Start date", "08/24/2026"],
        ["% Complete", "0.25"],
        ["Total % complete", ""],
        ["Work", "10.0"],
        ["Total work", ""]
      ]
    end
  end

  context "with multiple work packages" do
    shared_let(:wp1) { create(:work_package, project:, done_ratio: 25, subject: "WP1", type: type_a, id: 1) }
    shared_let(:wp2) { create(:work_package, project:, done_ratio: 0, subject: "WP2", type: type_a, id: 2) }
    shared_let(:wp3) { create(:work_package, project:, done_ratio: 0, subject: "WP3", type: type_b, id: 3) }
    shared_let(:wp4) { create(:work_package, project:, done_ratio: 0, subject: "WP4", type: type_a, id: 4) }

    context "when the query is grouped" do
      let(:query) do
        create(:query, project:, user:, column_names: %i(type subject id),
                       group_by: "type",
                       show_hierarchies: false, sort_criteria: [%w[type asc], %w[id asc]])
      end

      it "performs a successful grouped export" do
        type_a.update_column(:position, 1)
        type_b.update_column(:position, 2)
        data = CSV.parse instance.export!.content

        expect(data.size).to eq(5)
        expect(data.pluck(0)).to eq ["#{byte_order_mark}Type", "Type A", "Type A", "Type A", "Type B"]
      end
    end

    context "when the query is filtered" do
      let(:query) do
        create(:query, project:, user:, column_names: %i(subject done_ratio))
          .tap do |query|
          query.add_filter "done_ratio", "=", [25]
        end
      end

      it "performs a successful grouped export" do
        data = CSV.parse instance.export!.content

        expect(data.size).to eq(2)
        expect(data.last).to include(wp1.name)
      end
    end

    context "when the query is manually ordered" do
      let(:query) do
        create(
          :query, project:, user:,
                  column_names: %i(subject done_ratio),
                  sort_criteria: [[:manual_sorting, "asc"]]
        )
      end

      before do
        OrderedWorkPackage.delete_all
        OrderedWorkPackage.create(query:, work_package: wp4, position: 0)
        OrderedWorkPackage.create(query:, work_package: wp2, position: 1)
        OrderedWorkPackage.create(query:, work_package: wp1, position: 2)
        OrderedWorkPackage.create(query:, work_package: wp3, position: 3)
      end

      after do
        OrderedWorkPackage.delete_all
      end

      it "performs a successful manually ordered export" do
        data = CSV.parse instance.export!.content

        expect(data.size).to eq(5)
        expect(data.pluck(0)).to eq %w[WP4 WP2 WP1 WP3].unshift("#{byte_order_mark}Subject")
      end
    end
  end
end
