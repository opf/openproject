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

RSpec.describe Import::JiraOpenProjectReference do
  let(:jira) { create(:jira) }
  let(:author) { create(:user) }
  let(:jira_import) { create(:jira_import, jira:, author:) }
  let(:other_import) { create(:jira_import, jira:, author:) }
  let(:jira_project) { create(:jira_project, jira_import:) }
  let(:jira_version) { create(:jira_version, jira_import:, jira_project:) }
  let(:version) { create(:version) }

  subject(:reference) { create(:jira_open_project_reference, jira_import:) }

  describe "associations" do
    it { is_expected.to belong_to(:jira_import).class_name("Import::JiraImport") }
  end

  describe ".add" do
    it "references the OpenProject entity with the Jira entity in the import" do
      jira_import.references.add(op_leg: version, jira_leg: jira_version, uses_existing: false)

      expect(jira_import.references.find_op_leg(jira_version)).to eq(version)
    end

    it "keeps one reference when the entity is linked again" do
      2.times { jira_import.references.add(op_leg: version, jira_leg: jira_version, uses_existing: false) }

      expect(jira_import.references.count).to eq(1)
    end
  end

  describe ".find_op_leg" do
    context "when the import references the Jira entity" do
      before do
        create(:jira_open_project_reference, jira_import:,
                                             jira_entity_class: "Import::JiraVersion", jira_entity_id: jira_version.id.to_s,
                                             op_entity_class: "Version", op_entity_id: version.id.to_s)
      end

      it "returns the OpenProject entity" do
        expect(jira_import.references.find_op_leg(jira_version)).to eq(version)
      end
    end

    context "when no reference exists" do
      it "returns nil" do
        expect(jira_import.references.find_op_leg(jira_version)).to be_nil
      end
    end

    context "when only another import references the Jira entity" do
      before do
        create(:jira_open_project_reference, jira_import: other_import,
                                             jira_entity_class: "Import::JiraVersion", jira_entity_id: jira_version.id.to_s,
                                             op_entity_class: "Version", op_entity_id: version.id.to_s)
      end

      it "returns nil" do
        expect(jira_import.references.find_op_leg(jira_version)).to be_nil
      end
    end
  end

  describe ".find_op_leg!" do
    context "when no reference exists" do
      it "raises a RecordNotFound" do
        expect { jira_import.references.find_op_leg!(jira_version) }
          .to raise_error(ActiveRecord::RecordNotFound,
                          "Reference was expected to be found, but it was not. Import::JiraVersion with id #{jira_version.id}")
      end
    end
  end

  describe ".find_op_leg_by_name!" do
    let(:status) { create(:status, name: "In Progress") }

    context "when the import references a record by name" do
      before do
        create(:jira_open_project_reference, jira_import:, op_entity_class: "Status", op_entity_id: status.id.to_s)
      end

      it "returns it, ignoring case" do
        expect(jira_import.references.find_op_leg_by_name!(Status, "in progress")).to eq(status)
      end
    end

    context "when the named reference belongs to another import" do
      before do
        create(:jira_open_project_reference, jira_import: other_import,
                                             op_entity_class: "Status", op_entity_id: status.id.to_s)
      end

      it "raises a RecordNotFound" do
        expect { jira_import.references.find_op_leg_by_name!(Status, "In Progress") }
          .to raise_error(ActiveRecord::RecordNotFound)
      end
    end
  end

  describe "#op_leg" do
    context "when op_entity exists" do
      let(:user) { create(:user) }
      let(:reference) do
        create(:jira_open_project_reference,
               jira_import:,
               op_entity_id: user.id.to_s,
               op_entity_class: "User")
      end

      it "returns the OpenProject entity" do
        expect(reference.op_leg).to eq(user)
      end
    end

    context "when op_entity does not exist" do
      let(:reference) do
        create(:jira_open_project_reference,
               jira_import:,
               op_entity_id: "999999",
               op_entity_class: "User")
      end

      it "raises a LegNotFoundError with descriptive message" do
        expect { reference.op_leg }
          .to raise_error(described_class::LegNotFoundError, "User with id 999999 not found!")
      end
    end

    context "when op_entity_class is nil" do
      let(:reference) do
        create(:jira_open_project_reference,
               jira_import:,
               op_entity_id: "123",
               op_entity_class: nil)
      end

      it "returns nil" do
        expect(reference.op_leg).to be_nil
      end
    end
  end

  describe "#jira_leg" do
    context "when jira_entity exists" do
      let(:jira_user) { create(:jira_user, jira_import:) }
      let(:reference) do
        create(:jira_open_project_reference,
               jira_import:,
               jira_entity_id: jira_user.id.to_s,
               jira_entity_class: "Import::JiraUser")
      end

      it "returns the Jira entity" do
        expect(reference.jira_leg).to eq(jira_user)
      end
    end

    context "when jira_entity does not exist" do
      let(:reference) do
        create(:jira_open_project_reference,
               jira_import:,
               jira_entity_id: "999999",
               jira_entity_class: "Import::JiraUser")
      end

      it "raises a LegNotFoundError with descriptive message" do
        expect { reference.jira_leg }
          .to raise_error(described_class::LegNotFoundError, "Import::JiraUser with id 999999 not found!")
      end
    end

    context "when jira_entity_class is nil" do
      let(:reference) do
        create(:jira_open_project_reference,
               jira_import:,
               jira_entity_id: "123",
               jira_entity_class: nil)
      end

      it "returns nil" do
        expect(reference.jira_leg).to be_nil
      end
    end
  end
end
