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

RSpec.describe "AI subject suggestion", :skip_csrf, type: :rails_request,
                                                    with_flag: { ai_text_actions: true } do
  shared_let(:type) { create(:type, name: "Feature") }
  shared_let(:criteria) { create(:text_wp_custom_field, name: "Acceptance criteria", types: [type]) }
  shared_let(:generated_type) { create(:type, :with_subject_pattern) }
  shared_let(:bug_type) { create(:type, name: "Bug") }
  shared_let(:project) { create(:project, types: [type, generated_type, bug_type]) }
  shared_let(:work_package) { create(:work_package, project:, type:, description: "Export members as CSV.") }
  shared_let(:user) do
    create(:user, member_with_permissions: { project => %i[view_work_packages edit_work_packages add_work_packages] })
  end
  shared_let(:viewer) { create(:user, member_with_permissions: { project => %i[view_work_packages] }) }

  let(:gateway) { AI::TextTransforms::FakeGateway.new(deltas: ["**Export project members** as CSV\n\nBased on the description."]) }
  let(:new_work_package) { { project_id: project.id, type_id: type.id } }

  current_user { user }

  before do
    allow(AI::TextTransforms::Gateway).to receive(:build).and_return(gateway)
  end

  describe "GET show" do
    it "answers with no content when the suggestion is available" do
      get ai_subject_suggestion_path, params: { work_package_id: work_package.id }

      expect(response).to have_http_status(:no_content)
    end

    it "is unprocessable when the type generates the subject" do
      get ai_subject_suggestion_path, params: { project_id: project.id, type_id: generated_type.id }

      expect(response).to have_http_status(:unprocessable_content)
    end
  end

  describe "POST create" do
    it "returns the sanitized subject and leaves the work package unchanged" do
      expect { post ai_subject_suggestion_path, params: { work_package_id: work_package.id }, as: :json }
        .not_to(change { work_package.reload.attributes })

      expect(response).to have_http_status(:ok)
      expect(response.parsed_body).to eq("subject" => "Export project members as CSV")
      expect(gateway.calls.sole[:user]).to include("Type: Feature", "Export members as CSV.")
    end

    it "uses the type chosen in the form of a saved work package" do
      post ai_subject_suggestion_path,
           params: { work_package_id: work_package.id, type_id: bug_type.id, description: "Text" },
           as: :json

      expect(gateway.calls.sole[:user]).to start_with("Type: Bug")
    end

    it "is not found for a form type the project does not use" do
      post ai_subject_suggestion_path,
           params: { work_package_id: work_package.id, type_id: create(:type).id, description: "Text" },
           as: :json

      expect(response).to have_http_status(:not_found)
      expect(gateway.calls).to be_empty
    end

    it "takes the description and long text fields of a new work package from the form" do
      post ai_subject_suggestion_path,
           params: new_work_package.merge(description: "From the form.",
                                          custom_fields: { criteria.id.to_s => "Criteria from the form." }),
           as: :json

      expect(response).to have_http_status(:ok)
      expect(gateway.calls.sole[:user]).to include("From the form.", "Criteria from the form.")
    end

    it "explains the failure when the LLM fails" do
      allow(AI::TextTransforms::Gateway).to receive(:build)
        .and_return(AI::TextTransforms::FakeGateway.new(error: AI::TextTransforms::Errors::TimedOut.new("slow")))

      post ai_subject_suggestion_path, params: { work_package_id: work_package.id }, as: :json

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.parsed_body).to eq("error" => I18n.t("ai.text_transform.errors.timeout"))
    end

    it "is not found for a work package the user cannot see" do
      post ai_subject_suggestion_path, params: { work_package_id: create(:work_package).id }, as: :json

      expect(response).to have_http_status(:not_found)
      expect(gateway.calls).to be_empty
    end
  end

  context "when the LLM is not ready" do
    let(:gateway) { AI::TextTransforms::FakeGateway.new(ready: false) }

    it "is unprocessable and does not ask the model" do
      get ai_subject_suggestion_path, params: { work_package_id: work_package.id }
      expect(response).to have_http_status(:unprocessable_content)

      post ai_subject_suggestion_path, params: { work_package_id: work_package.id }, as: :json
      expect(response.parsed_body).to eq("error" => I18n.t("ai.text_transform.errors.not_available"))
      expect(gateway.calls).to be_empty
    end
  end

  context "when the text assistant is disabled", with_flag: { ai_text_actions: false } do
    it "is not found" do
      post ai_subject_suggestion_path, params: { work_package_id: work_package.id }, as: :json

      expect(response).to have_http_status(:not_found)
      expect(gateway.calls).to be_empty
    end
  end

  context "when not logged in" do
    current_user { User.anonymous }

    it "rejects the request without asking the model" do
      get ai_subject_suggestion_path, params: { work_package_id: work_package.id }, as: :json
      expect(response).to have_http_status(:unauthorized)

      post ai_subject_suggestion_path, params: { work_package_id: work_package.id }, as: :json
      expect(response).to have_http_status(:unauthorized)
      expect(gateway.calls).to be_empty
    end
  end

  context "for a user who may only view work packages" do
    current_user { viewer }

    %w[saved new].each do |kind|
      it "is forbidden for a #{kind} work package" do
        params = kind == "saved" ? { work_package_id: work_package.id } : new_work_package
        post ai_subject_suggestion_path, params: params.merge(description: "Text"), as: :json

        expect(response).to have_http_status(:forbidden)
        expect(gateway.calls).to be_empty
      end
    end
  end
end
