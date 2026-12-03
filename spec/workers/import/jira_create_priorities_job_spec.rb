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

RSpec.describe Import::JiraCreatePrioritiesJob do
  include_context "with a jira demo issue"

  def references
    Import::JiraOpenProjectReference.where(jira_import:, op_entity_class: "IssuePriority")
  end

  describe "#perform" do
    it "creates a priority per jira priority the issues use" do
      expect { create_priorities }.to change(IssuePriority, :count).by(1)

      expect(IssuePriority.last.name).to eq("Highest")
    end

    it "references the created priority with its jira priority, so the revert can remove it" do
      create_priorities

      expect(references.map { [it.op_leg, it.jira_leg, it.uses_existing] })
        .to eq([[IssuePriority.find_by!(name: "Highest"), jira_priority, false]])
    end

    it "creates nothing new when the import is run again" do
      create_priorities

      expect { create_priorities }.to not_change(IssuePriority, :count).and not_change(references, :count)
    end

    context "when a priority with the same name already exists in a different case" do
      let!(:existing_priority) { create(:issue_priority, name: "HIGHEST") }

      it "reuses it instead of creating a second one" do
        expect { create_priorities }.not_to change(IssuePriority, :count)
      end

      it "references it as pre-existing, so the revert leaves it alone" do
        create_priorities

        expect(references.map { [it.op_leg, it.uses_existing] }).to eq([[existing_priority, true]])
      end
    end

    context "when the priority is hidden in the jira field configuration" do
      let(:jira_issue_payload) do
        JSON.parse(Rails.root.join("spec/fixtures/import/jira/issue_without_priority.json").read)
      end

      it "creates nothing" do
        expect { create_priorities }.not_to change(IssuePriority, :count)
      end
    end
  end
end
