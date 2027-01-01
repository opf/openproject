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

require "rails_helper"

RSpec.describe Backlogs::CommonHelper do
  current_user { build_stubbed(:user) }

  let(:params) { {} }

  before do
    allow(helper).to receive(:params).and_return(ActionController::Parameters.new(params))
  end

  describe "#user_allowed?" do
    let(:default_project) { build_stubbed(:project) }
    let(:explicit_project) { build_stubbed(:project) }

    before do
      without_partial_double_verification do
        allow(helper).to receive_messages(current_user:, project: default_project)
      end

      mock_permissions_for(current_user) do |mock|
        mock.allow_in_project(:create_sprints, project: explicit_project)
      end
    end

    it "checks permissions in the provided project when given" do
      expect(helper.user_allowed?(:create_sprints, project: explicit_project)).to be true
    end

    it "checks permissions in the default project when none is given" do
      expect(helper.user_allowed?(:create_sprints)).to be false
    end
  end

  describe "#batch_selection_allowed?" do
    let(:project) { build_stubbed(:project) }

    before do
      # The helper resolves the actor through `current_user`, which a bare
      # helper object does not define; the describe above stubs it the same
      # way.
      without_partial_double_verification do
        allow(helper).to receive_messages(current_user:)
      end

      mock_permissions_for(current_user) do |mock|
        mock.allow_in_project(*permissions, project:)
      end
    end

    context "when the user may manage sprint items" do
      let(:permissions) { %i[manage_sprint_items] }

      it "offers batch selection" do
        expect(helper.batch_selection_allowed?(project)).to be true
      end
    end

    context "when the user may only view" do
      let(:permissions) { %i[view_sprints view_work_packages] }

      it "does not offer batch selection" do
        expect(helper.batch_selection_allowed?(project)).to be false
      end
    end
  end

  describe "#backlog_filters" do
    context "with no params" do
      let(:params) { {} }

      it "returns filters with empty to_h" do
        expect(helper.backlog_filters.to_h).to eq({})
      end
    end

    context "with all: '1'" do
      let(:params) { { all: "1" } }

      it "returns filters with all: true in to_h" do
        expect(helper.backlog_filters.to_h).to eq({ all: true })
      end
    end

    context "with bucket_ids and sprint_ids" do
      let(:params) { { bucket_ids: %w[1 inbox].to_json, sprint_ids: "3".to_json } }

      it "includes both in to_h" do
        expect(helper.backlog_filters.to_h).to eq({ bucket_ids: %w[1 inbox].to_json, sprint_ids: "3".to_json })
      end
    end

    context "with bucket_ids and sprint_ids as JSON strings" do
      let(:params) { { bucket_ids: %w[1 inbox].to_json, sprint_ids: "3".to_json } }

      it "parses them" do
        expect(helper.backlog_filters).to have_attributes(bucket_ids: [1, "inbox"], sprint_ids: [3])
      end
    end

    context "with bucket_ids as a hash (e.g. bucket_ids[0]=1)" do
      let(:params) { { bucket_ids: { "0" => "1" } } }

      it "filters out the hash-form bucket_ids" do
        expect(helper.backlog_filters.bucket_ids).to be_nil
      end
    end

    context "with a filters param" do
      let(:params) { { filters: 'status_id = "1"' } }

      it "includes it in to_h" do
        expect(helper.backlog_filters.to_h).to eq({ filters: 'status_id = "1"' })
      end
    end

    context "with unpermitted params" do
      let(:params) { { bucket_ids: "1", evil: "true" } }

      it "filters them out" do
        expect(helper.backlog_filters.to_h).to eq(bucket_ids: "1".to_json)
      end
    end
  end

  describe "#backlog_filter_params" do
    let(:params) { { bucket_ids: %w[1 2].to_json, all: "1" } }

    it "returns the same hash as backlog_filters.to_h" do
      expect(helper.backlog_filter_params).to eq(helper.backlog_filters.to_h)
    end

    context "with a filters param" do
      let(:params) { { bucket_ids: %w[1 2].to_json, filters: 'status_id = "1"' } }

      it "carries the filters param through alongside bucket_ids/sprint_ids/all" do
        expect(helper.backlog_filter_params).to eq(
          { bucket_ids: %w[1 2].to_json, filters: 'status_id = "1"' }
        )
      end
    end
  end

  describe "#backlogs_container_src" do
    let(:project) { build_stubbed(:project) }

    it "is the backlog path without a query" do
      expect(helper.backlogs_container_src(project)).to eq(helper.project_backlogs_backlog_path(project))
    end

    context "with a query" do
      before { helper.request.env["QUERY_STRING"] = "filters=subject+%7E+%22foo%22&all=1" }

      it "keeps the query encoded as the browser sent it" do
        expect(helper.backlogs_container_src(project))
          .to eq("#{helper.project_backlogs_backlog_path(project)}?filters=subject+%7E+%22foo%22&all=1")
      end
    end
  end

  describe "#filtered_buckets_for" do
    let(:project) { create(:project) }
    let!(:bucket_a) { create(:backlog_bucket, project:) }
    let!(:bucket_b) { create(:backlog_bucket, project:) }

    context "with no bucket_ids filter" do
      let(:params) { {} }

      it "returns all buckets for the project" do
        expect(helper.filtered_buckets_for(project)).to contain_exactly(bucket_a, bucket_b)
      end
    end

    context "when only inbox is selected" do
      let(:params) { { bucket_ids: "inbox".to_json } }

      it "returns no buckets" do
        expect(helper.filtered_buckets_for(project)).to be_empty
      end
    end

    context "when inbox and a specific bucket are selected" do
      let(:params) { { bucket_ids: [bucket_a.id.to_s, "inbox"].to_json } }

      it "returns only the selected bucket" do
        expect(helper.filtered_buckets_for(project)).to contain_exactly(bucket_a)
      end
    end

    context "when only specific bucket IDs are selected" do
      let(:params) { { bucket_ids: bucket_a.id.to_s.to_json } }

      it "returns only the matching bucket" do
        expect(helper.filtered_buckets_for(project)).to contain_exactly(bucket_a)
      end
    end
  end

  describe "#filtered_sprints_for" do
    current_user { create(:admin) }

    let(:project) { create(:project, enabled_module_names: %w[backlogs]) }
    let!(:sprint_a) { create(:sprint, project:) }
    let!(:sprint_b) { create(:sprint, project:) }
    let!(:completed_sprint) { create(:sprint, :completed, project:) }

    context "with no sprint_ids filter" do
      it "returns all not completed sprints for the project" do
        expect(helper.filtered_sprints_for(project)).to contain_exactly(sprint_a, sprint_b)
      end
    end

    context "when specific sprint IDs are selected" do
      let(:params) { { sprint_ids: sprint_a.id.to_s.to_json } }

      it "returns only the matching sprint" do
        expect(helper.filtered_sprints_for(project)).to contain_exactly(sprint_a)
      end
    end

    context "when a completed sprint is selected" do
      let(:params) { { sprint_ids: [sprint_a.id.to_s, completed_sprint.id.to_s].to_json } }

      it "does not return the completed sprint" do
        expect(helper.filtered_sprints_for(project)).to contain_exactly(sprint_a)
      end
    end
  end

  describe "#all_sprints_for", with_flag: { team_managed_sprints: true } do
    current_user { create(:admin) }

    let(:owner) do
      create(:project, enabled_module_names: %w[backlogs],
                       sprint_sharing: Projects::SprintSettings::SHARE_SUBPROJECTS,
                       sprint_management: Projects::SprintSettings::TEAM_MANAGED)
    end
    let(:project) do
      create(:project, parent: owner, enabled_module_names: %w[backlogs],
                       sprint_sharing: Projects::SprintSettings::RECEIVE_SHARED)
    end
    let!(:planned_first) { create(:sprint, project: owner, start_date: Date.new(2025, 9, 1), finish_date: Date.new(2025, 9, 10)) }
    let!(:started_second) do
      create(:sprint, project: owner, start_date: Date.new(2025, 9, 11), finish_date: Date.new(2025, 9, 20))
    end

    before { create(:sprint_execution, sprint: started_second, project:) }

    it "places the sprint the project started first" do
      expect(helper.all_sprints_for(project)).to eq([started_second, planned_first])
    end
  end
end
