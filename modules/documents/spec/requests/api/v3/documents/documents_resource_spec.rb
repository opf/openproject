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
require "rack/test"

RSpec.describe "API v3 documents resource" do
  include Rack::Test::Methods
  include API::V3::Utilities::PathHelper

  let(:current_user) do
    create(:user, member_with_roles: { project => role })
  end
  let(:document) { create(:document, project:) }
  let(:invisible_document) { create(:document, project: other_project) }
  let(:project) { create(:project) }
  let(:other_project) { create(:project) }
  let(:role) { create(:project_role, permissions:) }
  let(:permissions) { %i(view_documents) }

  subject(:response) { last_response }

  before do
    login_as(current_user)
  end

  describe "GET /api/v3/documents" do
    let(:path) { api_v3_paths.documents }

    before do
      document
      invisible_document

      get path
    end

    it "returns 200 OK" do
      expect(subject.status)
        .to be(200)
    end

    it "returns a Collection of visible documents" do
      expect(subject.body)
        .to be_json_eql("Collection".to_json)
        .at_path("_type")

      expect(subject.body)
        .to be_json_eql(1.to_json)
        .at_path("total")

      expect(subject.body)
        .to be_json_eql("Document".to_json)
        .at_path("_embedded/elements/0/_type")

      expect(subject.body)
        .to be_json_eql(document.title.to_json)
        .at_path("_embedded/elements/0/title")
    end

    context "when filtering by project" do
      let(:filters) { [{ project: { operator: "=", values: [filter_value] } }] }
      let(:path) { "#{api_v3_paths.documents}?filters=#{CGI.escape(JSON.dump(filters))}" }

      shared_examples "returns the documents of the project" do
        it "returns 200 OK" do
          expect(subject.status)
            .to be(200)
        end

        it "returns only the documents of the project" do
          expect(subject.body)
            .to be_json_eql(1.to_json)
            .at_path("total")

          expect(subject.body)
            .to be_json_eql(document.id.to_json)
            .at_path("_embedded/elements/0/id")
        end
      end

      context "with the project id" do
        let(:filter_value) { project.id.to_s }

        it_behaves_like "returns the documents of the project"
      end

      context "with the project identifier" do
        let(:filter_value) { project.identifier }

        it_behaves_like "returns the documents of the project"
      end

      context "with a semantic project identifier", with_settings: { work_packages_identifier: "semantic" } do
        let(:project) { create(:project, identifier: "SDT") }
        let(:filter_value) { "SDT" }

        it_behaves_like "returns the documents of the project"
      end

      context "with the project identifier in a different case" do
        let(:filter_value) { project.identifier.upcase }

        it_behaves_like "returns the documents of the project"
      end

      context "with an unknown project identifier" do
        let(:filter_value) { "does-not-exist" }

        it "returns no documents" do
          expect(subject.status)
            .to be(200)

          expect(subject.body)
            .to be_json_eql(0.to_json)
            .at_path("total")
        end
      end

      context "with an unknown project identifier and the not equals operator" do
        let(:filters) { [{ project: { operator: "!", values: ["does-not-exist"] } }] }

        it "returns all visible documents" do
          expect(subject.status)
            .to be(200)

          expect(subject.body)
            .to be_json_eql(1.to_json)
            .at_path("total")
        end
      end
    end
  end

  describe "GET /api/v3/documents/:id" do
    let(:path) { api_v3_paths.document(document.id) }

    before do
      get path
    end

    it "returns 200 OK" do
      expect(subject.status)
        .to be(200)
    end

    it "returns the document" do
      expect(subject.body)
        .to be_json_eql("Document".to_json)
        .at_path("_type")

      expect(subject.body)
        .to be_json_eql(document.id.to_json)
        .at_path("id")
    end

    context "when the document has content_binary" do
      before do
        document.update!(content_binary: "base64string")

        get path
      end

      it "includes content_binary field" do
        expect(subject.body)
          .to be_json_eql(document.content_binary.to_json)
          .at_path("contentBinary")
      end
    end

    context "when lacking permissions" do
      let(:permissions) { [] }

      it "returns 404 NOT FOUND" do
        expect(subject.status)
          .to be(404)
      end
    end
  end

  describe "PATCH /api/v3/documents/:id" do
    let(:path) { api_v3_paths.document(document.id) }
    let(:permissions) { %i(view_documents manage_documents) }
    let(:request_body) do
      {
        title: "Updated Document Title",
        description: "Updated description",
        content_binary: "dGVzdCBkYXRh" # base64 encoded "test data"
      }
    end

    before do
      patch path, request_body.to_json, "CONTENT_TYPE" => "application/json"
    end

    it "returns 200 OK" do
      expect(subject.status).to be(200)
    end

    it "updates the document and returns updated document" do
      expect(subject.body)
        .to be_json_eql("Document".to_json)
        .at_path("_type")

      expect(subject.body)
        .to be_json_eql("Updated Document Title".to_json)
        .at_path("title")

      expect(subject.body)
        .to be_json_eql("Updated description".to_json)
        .at_path("description/raw")

      expect(subject.body)
        .to be_json_eql("dGVzdCBkYXRh".to_json)
        .at_path("contentBinary")
    end

    context "with an unknown attribute" do
      let(:request_body) do
        {
          title: "Updated Document Title",
          foo: "bar"
        }
      end

      it "ignores it and updates the document" do
        expect(subject.status).to be(200)
        expect(document.reload.title).to eq("Updated Document Title")
      end
    end

    context "with a project_id in the body" do
      let(:target_project) { create(:project, members: { current_user => role }) }
      let(:request_body) do
        {
          title: "Updated Document Title",
          project_id: target_project.id
        }
      end

      it "does not move the document" do
        expect(subject.status).to be(200)
        expect(document.reload.project_id).to eq(project.id)
      end
    end

    context "with an attribute of the wrong type" do
      let(:request_body) do
        {
          title: "Updated Document Title",
          description: { raw: "Updated description" }
        }
      end

      it "returns 400 BAD REQUEST" do
        expect(subject.status).to be(400)
      end

      it "does not update the document" do
        expect(document.reload.title).not_to eq("Updated Document Title")
      end
    end

    context "with a malformed body" do
      before do
        patch path, "{ not json", "CONTENT_TYPE" => "application/json"
      end

      it "returns 400 BAD REQUEST" do
        expect(subject.status).to be(400)
      end
    end

    context "when lacking edit permissions" do
      let(:permissions) { %i(view_documents) }

      it "returns 403 FORBIDDEN" do
        expect(subject.status)
          .to be(403)
      end

      context "when trying to move document to another project where user can manage documents" do
        let(:target_project) { create(:project, members: { current_user => target_role }) }
        let(:target_role) { create(:project_role, permissions: %i(view_documents manage_documents)) }
        let(:request_body) do
          {
            project_id: target_project.id,
            title: "Moved Document Title"
          }
        end

        it "returns 403 FORBIDDEN" do
          expect(subject.status).to be(403)
        end

        it "does not move the document to another project" do
          expect(document.reload.project_id).to eq(project.id)
        end
      end
    end

    context "when lacking view permissions" do
      let(:permissions) { [] }

      it "returns 404 NOT FOUND" do
        expect(subject.status)
          .to be(404)
      end
    end
  end
end
