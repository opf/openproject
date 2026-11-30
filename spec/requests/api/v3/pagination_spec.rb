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

RSpec.describe "API v3 collection pagination", content_type: :json,
                                               with_settings: { per_page_options: "5,10", apiv3_max_page_size: 40 } do
  create_shared_association_defaults_for_work_package_factory
  current_user { create(:admin) }

  shared_examples "a paginated collection" do
    let(:ids) { records.map(&:id).sort.reverse }
    let(:filters) { [{ id: { operator: "=", values: ids.map(&:to_s) } }].to_json }
    let(:sort) { [%w[id desc]].to_json }

    def fetch_page(**params)
      get path, { filters:, sortBy: sort }.merge(params)
      expect(last_response).to have_http_status(:ok)
      JSON.parse(last_response.body)
    end

    def count_queries(queries)
      queries.log.grep(/\ASELECT COUNT.*? FROM "#{table}"/im)
    end

    def page_queries(queries)
      queries.log.grep(/\ASELECT #{page_projection} FROM "#{table}".*ORDER BY.*LIMIT.*OFFSET/im)
    end

    it "keeps the query and one-based page numbers in HAL links" do
      filters
      body = nil
      queries = ActiveRecord::QueryRecorder.new { body = fetch_page(offset: 2, pageSize: 2) }
      expect(count_queries(queries).size).to eq(1)
      expect(page_queries(queries).size).to eq(1)
      expect(body).to include("offset" => 2, "pageSize" => 2, "total" => 5, "count" => 2)
      expect(body.dig("_embedded", "elements").pluck("id")).to eq(ids.slice(2, 2))

      links = body.fetch("_links")
      { self: [2, 2], previousByOffset: [1, 2], nextByOffset: [3, 2],
        jumpTo: ["{offset}", 2], changeSize: [2, "{size}"] }.each do |name, (page, size)|
        href = links.fetch(name.to_s).fetch("href")
        target, query = href.split("?", 2)
        expect(target).to eq(path)
        expect(Rack::Utils.parse_query(query)).to include("offset" => page.to_s, "pageSize" => size.to_s,
                                                          "filters" => filters, "sortBy" => sort)
      end
      expect(links.fetch("jumpTo")).to include("templated" => true)
      expect(links.fetch("changeSize")).to include("templated" => true)
    end

    it "uses the configured default and normalizes malformed and nonpositive pages to one" do
      [nil, "invalid", "0", "-2"].each do |offset|
        body = fetch_page(**{ offset: }.compact)
        expect(body).to include("offset" => 1, "pageSize" => 5, "count" => 5)
        expect(body.dig("_embedded", "elements").pluck("id")).to eq(ids)
      end
    end

    it "caps oversized page sizes and treats -1 as the maximum" do
      [-1, 41].each do |size|
        expect(fetch_page(pageSize: size)).to include("pageSize" => 40, "total" => 5, "count" => 5)
      end
    end

    it "counts once without fetching elements for a zero-sized page" do
      filters
      body = nil
      queries = ActiveRecord::QueryRecorder.new { body = fetch_page(offset: 2, pageSize: 0) }
      expect(body).to include("offset" => 2, "pageSize" => 0, "total" => 5, "count" => 0)
      expect(body.dig("_embedded", "elements")).to be_empty
      expect(count_queries(queries).size).to eq(1)
      expect(page_queries(queries)).to be_empty
      expect(queries.log.grep(/\ASELECT (?:DISTINCT )?"?#{table}"?\.\*/i)).to be_empty
    end

    it "preserves the requested offset and HAL links for a count-only page" do
      body = fetch_page(offset: 2, pageSize: 0)
      links = body.fetch("_links")
      { "self" => 2, "previousByOffset" => 1, "nextByOffset" => 3 }.each do |name, offset|
        query = Rack::Utils.parse_query(URI(links.fetch(name).fetch("href")).query)
        expect(query).to include("offset" => offset.to_s, "pageSize" => "0")
      end
    end

    it "accepts the largest signed bigint row offset" do
      body = fetch_page(offset: 2**63, pageSize: 1)
      expect(body).to include("offset" => 2**63, "pageSize" => 1, "total" => 5, "count" => 0)
      expect(body.dig("_embedded", "elements")).to be_empty
    end

    it "returns not found for a row offset one past the database limit when Rails renders the exception" do
      config = Rails.application.env_config.merge("action_dispatch.show_exceptions" => :all,
                                                  "action_dispatch.show_detailed_exceptions" => false)
      allow(Rails.application).to receive(:env_config).and_return(config)
      get path, { offset: (2**63) + 1, pageSize: 1 }
      expect(last_response).to have_http_status(:not_found)
    end
  end

  describe "projects" do
    let(:table) { "projects" }
    let(:page_projection) { /"projects"\.\*/ }
    let(:path) { "/api/v3/projects" }

    shared_let(:records) { create_list(:project, 5) }

    it_behaves_like "a paginated collection"
  end

  describe "work packages" do
    let(:table) { "work_packages" }
    let(:page_projection) { /"work_packages"\."id"/ }
    let(:path) { "/api/v3/work_packages" }

    shared_let(:records) { create_list(:work_package, 5, project: create(:project)) }

    it_behaves_like "a paginated collection"
  end
end
