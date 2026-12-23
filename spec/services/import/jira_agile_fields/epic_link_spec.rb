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

RSpec.describe Import::JiraAgileFields::EpicLink do
  describe ".from_staged_fields" do
    shared_let(:jira) { create(:jira) }
    shared_let(:author) { create(:user) }

    let(:jira_import) { create(:jira_import, jira:, author:) }
    let(:other_jira_import) { create(:jira_import, jira:, author:) }
    let(:service) { described_class.from_staged_fields(jira_import) }

    subject(:keys) { service.instance_variable_get(:@keys) }

    def stage_field(id, name:, custom:, import: jira_import)
      create(:jira_field, jira_import: import, origin_id: id,
                          payload: { "id" => id, "name" => name, "schema" => { "custom" => custom } })
    end

    it "returns a service instance with the keys of the staged import's epic link fields" do
      stage_field("cf1", name: "Epic Link", custom: "com.pyxis.greenhopper.jira:gh-epic-link")
      stage_field("cf2", name: "エピックリンク", custom: "com.pyxis.greenhopper.jira:gh-epic-link")
      stage_field("cf3", name: "Epic Link", custom: "com.atlassian.jira.plugin.system.customfieldtypes:textfield")
      stage_field("cf4", name: "Epic Link", custom: "com.pyxis.greenhopper.jira:gh-epic-link", import: other_jira_import)
      stage_field("cf5", name: "Epic Name", custom: "com.pyxis.greenhopper.jira:gh-epic-label")

      expect(service).to be_a(described_class)
      expect(keys).to contain_exactly("cf1", "cf2")
    end
  end

  describe "#epic_key" do
    let(:service) { described_class.new(%w[cf1 cf2]) }

    def epic_key_for(fields)
      service.epic_key(build(:jira_issue, payload: { "fields" => fields }))
    end

    it "returns the epic key of the field" do
      expect(epic_key_for("cf1" => "DPPP-10")).to eq("DPPP-10")
    end

    it "returns nil when no field is set" do
      expect(epic_key_for("cf1" => nil)).to be_nil
      expect(epic_key_for("summary" => "No epic")).to be_nil
    end

    it "takes the first field with a value" do
      expect(epic_key_for("cf1" => nil, "cf2" => "DPPP-11")).to eq("DPPP-11")
    end

    it "prefers the first field" do
      expect(epic_key_for("cf1" => "DPPP-10", "cf2" => "DPPP-11")).to eq("DPPP-10")
    end

    context "without keys" do
      let(:service) { described_class.new([]) }

      it "returns nil" do
        expect(epic_key_for("cf1" => "DPPP-10")).to be_nil
      end
    end
  end
end
