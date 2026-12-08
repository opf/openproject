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

RSpec.describe Import::JiraAgileFields::StoryPoints do
  shared_let(:jira) { create(:jira) }
  shared_let(:author) { create(:user) }

  describe ".field?" do
    def jira_field(name, schema: { "type" => "number" })
      build(:jira_field, origin_id: "123", payload: { "id" => "123", "name" => name, "schema" => schema })
    end

    it "matches numeric Story Point fields" do
      expect(described_class.field?(jira_field("Story Points"))).to be(true)
      expect(described_class.field?(jira_field("story points"))).to be(true)
      expect(described_class.field?(jira_field("STORY POINTS"))).to be(true)
      expect(described_class.field?(jira_field("Story Points", schema: { "type" => "string" }))).to be(false)
      expect(described_class.field?(jira_field("story points", schema: { "type" => "option" }))).to be(false)
      expect(described_class.field?(jira_field("STORY POINTS", schema: { "type" => "string" }))).to be(false)
    end

    it "does not match numeric fields which only contain the name" do
      expect(described_class.field?(jira_field("Original story points"))).to be(false)
      expect(described_class.field?(jira_field("Story Points Estimate"))).to be(false)
      expect(described_class.field?(jira_field("story_points"))).to be(false)
    end
  end

  describe ".from_staged_fields" do
    let(:jira_import) { create(:jira_import, jira:, author:) }
    let(:other_jira_import) { create(:jira_import, jira:, author:) }
    let(:service) { described_class.from_staged_fields(jira_import) }

    subject(:keys) { service.instance_variable_get(:@keys) }

    it "returns a service instance with the keys of the staged import's story points fields" do
      create(:jira_field, jira_import:, origin_id: "cf1",
                          payload: { "id" => "cf1", "name" => "Story Points", "schema" => { "type" => "number" } })
      create(:jira_field, jira_import:, origin_id: "cf2",
                          payload: { "id" => "cf2", "name" => "Story Points", "schema" => { "type" => "number" } })
      create(:jira_field, jira_import:, origin_id: "cf3",
                          payload: { "id" => "cf3", "name" => "Other Points", "schema" => { "type" => "number" } })
      create(:jira_field, jira_import: other_jira_import, origin_id: "cf4",
                          payload: { "id" => "cf4", "name" => "Story Points", "schema" => { "type" => "number" } })
      create(:jira_field, jira_import:, origin_id: "cf5",
                          payload: { "id" => "cf5", "name" => "Story Points", "schema" => { "type" => "string" } })

      expect(service).to be_a(described_class)
      expect(keys).to contain_exactly("cf1", "cf2")
    end
  end

  describe "#value" do
    subject(:service) { described_class.new(["cf1", "cf2"]) }

    before { allow(Rails.logger).to receive(:warn) }

    def value_for(fields)
      jira_issue = build(:jira_issue, payload: { "fields" => fields })
      service.value(jira_issue)
    end

    it "returns a whole number as an integer" do
      expect(value_for("cf1" => 3.0)).to eq(3)
      expect(Rails.logger).not_to have_received(:warn)
    end

    it "cuts off float noise" do
      expect(value_for("cf1" => 3.0000000004)).to eq(3)
      expect(Rails.logger).not_to have_received(:warn)
    end

    it "returns nil when no value was set" do
      expect(value_for("cf1" => nil)).to be_nil
      expect(Rails.logger).not_to have_received(:warn)
    end

    it "rounds up and logs a warning" do
      expect(value_for("cf1" => 2.5)).to eq(3)
      expect(Rails.logger).to have_received(:warn).with("Rounded story points 2.5 to 3")
    end

    it "rounds up zero fractions to 1" do
      expect(value_for("cf1" => 0.1)).to eq(1)
      expect(Rails.logger).to have_received(:warn).with("Rounded story points 0.1 to 1")
    end

    it "returns nil when the key is missing" do
      expect(value_for("cf3" => 5)).to be_nil
      expect(Rails.logger).not_to have_received(:warn)
    end

    it "skips when the value to small for the range" do
      expect(value_for("cf1" => -1)).to be_nil
      expect(Rails.logger).to have_received(:warn).with("Skipping story points -1 outside of 0..9999").once
    end

    it "skips when the value is too big for the range" do
      expect(value_for("cf1" => 10_000)).to be_nil
      expect(Rails.logger).to have_received(:warn).with("Skipping story points 10000 outside of 0..9999").once
    end

    it "skips when the rounded value is too big for the range" do
      expect(value_for("cf1" => 9_999.5)).to be_nil
      expect(Rails.logger).to have_received(:warn).with("Skipping story points 9999.5 outside of 0..9999").once
    end

    it "accepts the value on the edge of the allowed range" do
      expect(value_for("cf1" => 9_999)).to eq(9_999)
      expect(Rails.logger).not_to have_received(:warn)
    end

    it "keeps zero" do
      expect(value_for("cf1" => 0.0)).to eq(0)
      expect(Rails.logger).not_to have_received(:warn)
    end

    it "prefers the first field" do
      expect(value_for("cf1" => 2.0, "cf2" => "5.2")).to eq(2)
      expect(Rails.logger).not_to have_received(:warn)
    end

    it "takes the first field with a value" do
      expect(value_for("cf1" => nil, "cf2" => "5.2")).to eq(6)
      expect(Rails.logger).to have_received(:warn).with("Rounded story points 5.2 to 6")
    end
  end
end
