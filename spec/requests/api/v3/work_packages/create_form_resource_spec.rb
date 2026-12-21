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

RSpec.describe "POST api/v3/workspaces/:id/work_packages/form" do
  include Rack::Test::Methods
  include API::V3::Utilities::PathHelper

  shared_let(:status) { create(:default_status) }
  shared_let(:priority) { create(:default_priority) }
  shared_let(:user) { create(:admin) }
  shared_let(:project) { create(:project_with_types) }
  shared_let(:type) { project.enabled_types.first }

  let(:path) { api_v3_paths.create_work_package_form }
  let(:parameters) { {} }

  before do
    login_as(user)
    post path, parameters.to_json, "CONTENT_TYPE" => "application/json"
  end

  subject(:response) { last_response }

  it "returns 200(OK)" do
    expect(response).to have_http_status(:ok)
  end

  it "is of type form" do
    expect(response.body).to be_json_eql("Form".to_json).at_path("_type")
  end

  it "has the available_projects link for creation in the schema" do
    expect(response.body)
      .to be_json_eql(api_v3_paths.available_projects_on_create.to_json)
      .at_path("_embedded/schema/project/_links/allowedValues/href")
  end

  describe "with empty parameters" do
    it "has 3 validation errors" do
      expect(subject.body).to have_json_size(3).at_path("_embedded/validationErrors")
    end

    it "has a validation error on subject" do
      expect(subject.body).to have_json_path("_embedded/validationErrors/subject")
    end

    it "has a validation error on type" do
      expect(subject.body).to have_json_path("_embedded/validationErrors/type")
    end

    it "has a validation error on project" do
      expect(subject.body).to have_json_path("_embedded/validationErrors/project")
    end
  end

  describe "with all minimum parameters" do
    let(:parameters) do
      {
        _links: {
          project: {
            href: "/api/v3/projects/#{project.id}"
          }
        },
        subject: "lorem ipsum"
      }
    end

    it "has 0 validation errors" do
      expect(subject.body).to have_json_size(0).at_path("_embedded/validationErrors")
    end

    it "has the default type active in the project set" do
      type_link = {
        href: "/api/v3/types/#{type.id}",
        title: type.name
      }

      expect(subject.body)
        .to be_json_eql(type_link.to_json)
        .at_path("_embedded/payload/_links/type")
    end
  end

  describe "with targetVersions (e.g. when duplicating a work package)" do
    shared_let(:version) { create(:version, project:) }

    let(:parameters) do
      {
        _links: {
          project: {
            href: "/api/v3/projects/#{project.id}"
          },
          version: {
            href: api_v3_paths.version(version.id)
          },
          targetVersions: [
            { href: api_v3_paths.version(version.id) }
          ]
        },
        subject: "lorem ipsum"
      }
    end

    it "has 0 validation errors" do
      expect(subject.body).to have_json_size(0).at_path("_embedded/validationErrors")
    end

    it "echoes the target versions in the payload although they are not persisted yet" do
      expect(subject.body)
        .to be_json_eql(api_v3_paths.version(version.id).to_json)
        .at_path("_embedded/payload/_links/targetVersions/0/href")
    end

    context "when multiple versions is inactive", with_settings: { work_package_multiple_versions: false } do
      it "also echoes the deprecated version in the payload" do
        expect(subject.body)
          .to be_json_eql(api_v3_paths.version(version.id).to_json)
          .at_path("_embedded/payload/_links/version/href")
      end
    end
  end

  describe "labels" do
    let(:parameters) do
      {
        _links: {
          project: { href: api_v3_paths.project(project.id) },
          labels: [{ href: nil, title: "Needs triage" }]
        },
        subject: "lorem ipsum"
      }
    end

    it "has 0 validation errors" do
      expect(subject.body).to have_json_size(0).at_path("_embedded/validationErrors")
    end

    it "echoes the pending name without creating the label" do
      expect(subject.body)
        .to be_json_eql({ href: nil, title: "Needs triage" }.to_json)
              .at_path("_embedded/payload/_links/labels/0")
      expect(Label.where(name: "Needs triage")).not_to exist
    end

    context "for a user who may add work packages but not create labels" do
      shared_let(:user) do
        create(:user, member_with_permissions: { project => %i[view_project view_work_packages add_work_packages] })
      end

      it "has a validation error on labels" do
        expect(subject.body).to have_json_path("_embedded/validationErrors/labels")
      end

      it "reports the unauthorized message" do
        expect(subject.body)
          .to be_json_eql("Labels #{I18n.t('activerecord.errors.messages.error_unauthorized')}".to_json)
                .at_path("_embedded/validationErrors/labels/message")
      end
    end
  end

  describe "with empty version links and no project (as sent back by the global creation form)" do
    let(:parameters) do
      {
        _links: {
          type: {
            href: api_v3_paths.type(type.id)
          },
          targetVersions: [],
          observedInVersions: []
        },
        subject: "lorem ipsum"
      }
    end

    it "has 1 validation error" do
      expect(subject.body).to have_json_size(1).at_path("_embedded/validationErrors")
    end

    it "has a validation error on project" do
      expect(subject.body).to have_json_path("_embedded/validationErrors/project")
    end
  end

  describe "custom fields" do
    context "when the custom field is required" do
      shared_let(:required_custom_field) do
        create(:work_package_custom_field,
               field_format: "string",
               name: "Department",
               is_required: true,
               types: [type])
      end

      context "when no custom field value is provided" do
        let(:parameters) do
          {
            subject: "new work package with CF",
            _links: {
              type: {
                href: "/api/v3/types/#{type.id}"
              },
              project: {
                href: "/api/v3/projects/#{project.id}"
              }
            }
          }
        end

        it "has validation errors for the required custom field" do
          expect(subject.body).to have_json_path("_embedded/validationErrors/customField#{required_custom_field.id}")
          expect(subject.body).not_to have_json_path("_links/commit")
        end

        it "explains the custom field error" do
          expect(subject.body)
            .to be_json_eql("Department can't be blank.".to_json)
            .at_path("_embedded/validationErrors/customField#{required_custom_field.id}/message")
        end
      end

      context "when the custom field is provided but empty" do
        let(:parameters) do
          {
            subject: "new work package with CF",
            "customField#{required_custom_field.id}" => "",
            _links: {
              type: {
                href: "/api/v3/types/#{type.id}"
              },
              project: {
                href: "/api/v3/projects/#{project.id}"
              }
            }
          }
        end

        it "has validation errors for the required custom field" do
          expect(subject.body).to have_json_path("_embedded/validationErrors/customField#{required_custom_field.id}")
          expect(subject.body).not_to have_json_path("_links/commit")
        end

        it "explains the custom field error" do
          expect(subject.body)
            .to be_json_eql("Department can't be blank.".to_json)
            .at_path("_embedded/validationErrors/customField#{required_custom_field.id}/message")
        end
      end

      context "when the custom field value is provided and valid" do
        let(:parameters) do
          {
            subject: "new work package with CF",
            "customField#{required_custom_field.id}" => "Engineering",
            _links: {
              type: {
                href: "/api/v3/types/#{type.id}"
              },
              project: {
                href: "/api/v3/projects/#{project.id}"
              }
            }
          }
        end

        it "has no validation errors" do
          expect(subject.body).to have_json_size(0).at_path("_embedded/validationErrors")
        end

        it "has a commit link" do
          expect(subject.body)
            .to be_json_eql(api_v3_paths.work_packages.to_json)
            .at_path("_links/commit/href")
        end

        it "has the custom field value in the payload" do
          expect(subject.body)
            .to be_json_eql("Engineering".to_json)
            .at_path("_embedded/payload/customField#{required_custom_field.id}")
        end
      end
    end
  end

  describe "with the marker to skip the default assignee" do
    shared_let(:category_assignee) do
      create(:user, member_with_permissions: { project => %i[view_work_packages work_package_assigned] })
    end
    shared_let(:category) { create(:category, project:, assigned_to: category_assignee) }

    let(:parameters) do
      {
        _links: {
          project: { href: api_v3_paths.project(project.id) },
          category: { href: api_v3_paths.category(category.id) }
        },
        subject: "lorem ipsum",
        _meta: { skipDefaultAssignee: true }
      }
    end

    it "echoes the marker in the payload" do
      expect(subject.body).to be_json_eql(true.to_json).at_path("_embedded/payload/_meta/skipDefaultAssignee")
    end

    it "keeps the work package unassigned when the payload is submitted for creation" do
      payload = JSON.parse(subject.body).dig("_embedded", "payload")

      post api_v3_paths.work_packages, payload.to_json, "CONTENT_TYPE" => "application/json"

      expect(WorkPackage.find_by!(subject: "lorem ipsum").assigned_to).to be_nil
    end
  end
end
