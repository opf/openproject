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

RSpec.describe "APIv3 work package create request bodies" do # rubocop:disable RSpec/DescribeClass
  create_operations =
    {
      "work_packages.yml" => "create_work_package",
      "project_work_packages.yml" => "create_project_work_package",
      "workspace_work_packages.yml" => "create_workspace_work_package"
    }

  create_operations.each do |file, operation_id|
    describe operation_id do
      let(:schema) { JsonSchemaLoader.new.load(request_body_schema_name(file, operation_id)) }

      it "accepts the payload that the endpoint description documents" do
        expect(create_payload.to_json).to match_json_schema(schema)
      end

      it "does not document read-only properties as writable" do
        read_only = properties_of(schema) - properties_of(write_model)
        expect(read_only).to be_empty, "#{operation_id} documents read only properties: #{read_only.inspect}"
      end
    end
  end

  def create_payload
    {
      "subject" => "A work package subject",
      "_links" => {
        "project" => { "href" => "/api/v3/projects/1" },
        "status" => { "href" => "/api/v3/statuses/1" },
        "type" => { "href" => "/api/v3/types/1" }
      }
    }
  end

  def request_body_schema_name(file, operation_id)
    post = YAML.load_file(Rails.root.join("docs/api/apiv3/paths", file)).fetch("post")
    raise "#{file} does not define the #{operation_id} operation" unless post["operationId"] == operation_id

    ref = post.dig("requestBody", "content", "application/json", "schema", "$ref")
    File.basename(ref, ".yml")
  end

  def write_model
    @write_model ||= JsonSchemaLoader.new.load("work_package_write_model")
  end

  def properties_of(schema)
    branches = [schema[:properties], *schema.fetch(:allOf, []).filter_map { |part| part[:properties] if part.is_a?(Hash) }]

    branches.compact.reduce({}, :merge).keys
  end
end
