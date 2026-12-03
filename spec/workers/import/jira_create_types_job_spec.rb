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

RSpec.describe Import::JiraCreateTypesJob do
  include_context "with a jira demo issue"

  def references
    Import::JiraOpenProjectReference.where(jira_import:, op_entity_class: "Type")
  end

  describe "#perform" do
    it "creates a type per jira issue type the issues use" do
      expect { create_types }.to change(Type, :count).by(1)

      expect(Type.last.name).to eq("Bug")
    end

    it "references the created type with its jira issue type, so the revert can remove it" do
      create_types

      expect(references.map { [it.op_leg, it.jira_leg, it.uses_existing] })
        .to eq([[Type.find_by!(name: "Bug"), jira_issue_type, false]])
    end

    context "when the import is run again" do
      before { create_types }

      it "creates nothing new" do
        expect { create_types }.to not_change(Type, :count).and not_change(references, :count)
      end

      it "keeps its own type revertable" do
        create_types

        expect(references.pluck(:uses_existing)).to eq([false])
      end
    end

    context "when the reference cannot be written" do
      before do
        allow(Import::JiraOpenProjectReference).to receive(:insert_all).and_raise("reference write failed")
      end

      it "rolls the type back, so a retry cannot mistake it for a pre-existing one" do
        expect { create_types }.to raise_error("reference write failed")

        expect(Type.where(name: "Bug")).to be_empty
      end
    end

    context "when several issues share the issue type" do
      before do
        create(:jira_issue, jira_import:, jira_project:,
                            payload: jira_issue_payload.merge("id" => "10406", "key" => "DPPP-7"))
      end

      it "creates it once" do
        expect { create_types }.to change(Type, :count).by(1)
      end
    end

    context "when no issue uses a jira issue type" do
      before do
        create(:jira_issue_type, jira_import:, origin_id: "10005", payload: { "id" => "10005", "name" => "Epic" })
      end

      it "does not create it" do
        create_types

        expect(Type.where(name: "Epic")).to be_empty
      end
    end

    context "when a type with the same name already exists in a different case" do
      let!(:existing_type) { create(:type, name: "BUG") }

      it "reuses it instead of creating a second one" do
        expect { create_types }.not_to change(Type, :count)
      end

      it "references it as pre-existing, so the revert leaves it alone" do
        create_types

        expect(references.map { [it.op_leg, it.uses_existing] }).to eq([[existing_type, true]])
      end
    end

    context "when the existing type does not allow project-specific variants" do
      before { create(:type, name: "Bug", allow_project_variants: false) }

      it "fails, so the import stops before it creates any project" do
        expect { create_types }
          .to raise_error('The type "Bug" does not allow project-specific variants. ' \
                          "Allow them in the type's settings, then retry the import.")
      end
    end

    context "when the issues of another import use other issue types" do
      let(:other_jira_import) { create(:jira_import, jira:, author:) }

      before do
        payload = jira_issue_payload.deep_dup.tap { |p| p["fields"]["issuetype"] = { "id" => "10005", "name" => "Epic" } }
        create(:jira_issue, jira_import: other_jira_import, origin_id: "10407", jira_project:, payload:)
      end

      it "ignores them" do
        create_types

        expect(Type.where(name: "Epic")).to be_empty
      end
    end
  end
end
