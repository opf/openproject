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

RSpec.describe Import::JiraCreateProjectTypeVariantsJob,
               with_settings: { work_packages_identifier: Setting::WorkPackageIdentifier::SEMANTIC } do
  include_context "with a jira demo issue"

  let(:project) { Project.find_by!(identifier: jira_project_key) }
  let(:type) { Type.find_by!(name: "Bug") }
  let(:role) { Role.find_by!(name: "JiraMember") }

  before do
    create_project_role
    create_types
    create_statuses
    create_project
  end

  def project_variant
    TypeVariant.owned_by(project).find_by!(type:)
  end

  def transitions_of(workflow)
    workflow.status_transitions.where(role:).pluck(:old_status_id, :new_status_id)
  end

  describe "#perform" do
    it "gives the project its own variant of the types its issues use" do
      create_project_type_variants

      expect(project.type_variant(type)).to eq(project_variant)
    end

    it "allows the JiraMember role every transition between all statuses on the variant's workflow" do
      create_project_type_variants

      status_ids = Status.pluck(:id)
      expect(transitions_of(project_variant.workflow)).to match_array(status_ids.product(status_ids))
    end

    it "leaves the type's default workflow alone" do
      create_project_type_variants

      expect(transitions_of(type.default_variant.workflow)).to be_empty
    end

    context "when it runs again" do
      before { create_project_type_variants }

      it "keeps the variant and doesn't duplicate its transitions" do
        expect { create_project_type_variants }
          .to not_change(TypeVariant, :count)
          .and(not_change { transitions_of(project_variant.workflow).size })
      end
    end

    context "when another project's issues use another type" do
      before do
        other_jira_project = create(:jira_project, jira_import:, payload: jira_project_payload)
        payload = jira_issue_payload.deep_dup.tap { |p| p["fields"]["issuetype"] = { "id" => "10005", "name" => "Epic" } }
        create(:jira_issue, jira_import:, origin_id: "10407", jira_project: other_jira_project, payload:)
        create(:jira_issue_type, jira_import:, origin_id: "10005", payload: { "id" => "10005", "name" => "Epic" })
        create_types
      end

      it "leaves that type out of the project" do
        create_project_type_variants

        expect(TypeVariant.owned_by(project).map(&:type)).to eq([type])
      end
    end

    context "when the type no longer allows project-specific variants" do
      before { type.update!(allow_project_variants: false) }

      it "fails without creating a variant" do
        expect { create_project_type_variants }
          .to raise_error(/allow project-specific variants/)
          .and not_change(TypeVariant, :count)
      end
    end
  end
end
