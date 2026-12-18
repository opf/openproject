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

RSpec.describe "Category assignee conflicts", type: :rails_request do
  shared_let(:project) { create(:project) }
  shared_let(:assignable) { %i[view_work_packages work_package_assigned] }
  shared_let(:alice) { create(:user, firstname: "Alice", member_with_permissions: { project => assignable }) }
  shared_let(:bob) { create(:user, firstname: "Bob", member_with_permissions: { project => assignable }) }
  shared_let(:alice_category) { create(:category, project:, name: "Alpha", assigned_to: alice) }
  shared_let(:bob_category) { create(:category, project:, name: "Beta", assigned_to: bob) }

  shared_let(:viewer) { create(:user, member_with_permissions: { project => %i[view_work_packages] }) }
  shared_let(:project_member) { create(:user, member_with_permissions: { project => %i[view_project] }) }
  shared_let(:stranger) { create(:user) }

  let(:user) { viewer }
  let(:category_ids) { [alice_category.id] }
  let(:assignee_id) { nil }
  let(:accept) { "application/json" }

  before do
    login_as(user)
    get project_work_packages_category_assignee_conflict_path(project),
        params: { category_ids:, assignee_id: }.compact,
        headers: { "Accept" => accept }
  end

  context "without permission to view work packages" do
    let(:user) { project_member }

    it { expect(response).to have_http_status(:forbidden) }
  end

  context "without access to the project" do
    let(:user) { stranger }

    it { expect(response).to have_http_status(:not_found) }
  end

  context "when requesting JSON" do
    subject(:body) { response.parsed_body }

    context "when exactly one default assignee is eligible and nobody is assigned" do
      it "resolves to assign with the assignee" do
        expect(body).to eq(
          "resolution" => "assign",
          "assignee" => { "id" => alice.id, "name" => alice.name, "href" => "/api/v3/users/#{alice.id}" }
        )
      end
    end

    context "when category_ids is malformed" do
      let(:category_ids) { { "a" => alice_category.id } }

      it { expect(body).to eq("resolution" => "none", "assignee" => nil) }
    end

    context "when the default assignees differ" do
      let(:category_ids) { [alice_category.id, bob_category.id] }

      it { expect(body).to eq("resolution" => "ask", "assignee" => nil) }
    end

    context "when the current assignee already is the default assignee" do
      let(:assignee_id) { alice.id }

      it { expect(body).to eq("resolution" => "none", "assignee" => nil) }
    end

    context "when the current assignee is not visible to the user" do
      let(:assignee_id) { stranger.id }

      it { expect(body).to eq("resolution" => "none", "assignee" => nil) }
    end

    context "when assignee_id is a hash" do
      let(:assignee_id) { { "a" => alice.id } }

      it { expect(body).to eq("resolution" => "none", "assignee" => nil) }
    end

    context "when assignee_id is an array" do
      let(:assignee_id) { [alice.id] }

      it { expect(body).to eq("resolution" => "none", "assignee" => nil) }
    end

    context "when assignee_id is blank" do
      let(:assignee_id) { "" }

      it { expect(body).to match("resolution" => "assign", "assignee" => hash_including("id" => alice.id)) }
    end

    context "when the current assignee does not exist" do
      let(:assignee_id) { 0 }

      it { expect(body).to eq("resolution" => "none", "assignee" => nil) }
    end
  end

  context "when requesting a turbo stream" do
    let(:accept) { "text/vnd.turbo-stream.html" }
    let(:category_ids) { [alice_category.id, bob_category.id] }

    it "renders the dialog" do
      expect(response).to have_http_status(:ok)
      expect(response.media_type).to eq("text/vnd.turbo-stream.html")
      expect(response.body).to include("action=\"dialog\"")
      expect(response.body).to include("Choose an assignee")
    end

    context "when the default assignee is unambiguous" do
      let(:category_ids) { [alice_category.id] }

      it { expect(response).to have_http_status(:no_content) }
    end

    context "when there is nothing to choose" do
      let(:category_ids) { [alice_category.id] }
      let(:assignee_id) { alice.id }

      it { expect(response).to have_http_status(:no_content) }
    end

    context "when assignee_id is malformed" do
      let(:assignee_id) { [bob.id] }

      it { expect(response).to have_http_status(:no_content) }
    end

    context "when the current assignee is not visible to the user" do
      let(:assignee_id) { stranger.id }

      it "renders no dialog" do
        expect(response).to have_http_status(:no_content)
        expect(response.body).to be_empty
      end
    end
  end
end
