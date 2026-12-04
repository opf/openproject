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

RSpec.describe "API v3 Wiki pages resource", content_type: :json do
  include Rack::Test::Methods
  include API::V3::Utilities::PathHelper

  let(:project) { create(:project, public: false) }
  let(:wiki) { create(:wiki, project:) }
  let(:user) { create(:user, member_with_permissions: { project => permissions }) }
  let(:permissions) { %i[view_wiki_pages edit_wiki_pages manage_wiki view_wiki_edits] }
  let(:wiki_page) { create(:wiki_page, wiki:, title: "Start", text: "Initial text") }

  before { login_as user }

  describe "GET /api/v3/wiki_pages/:id" do
    it "renders the complete wiki page representation" do
      get api_v3_paths.wiki_page(wiki_page.id)

      expect(last_response).to have_http_status(:ok)
      expect(last_response.body).to be_json_eql("WikiPage".to_json).at_path("_type")
      expect(last_response.body).to be_json_eql("Start".to_json).at_path("title")
      expect(last_response.body).to be_json_eql(api_v3_paths.wiki_page_form(wiki_page.id).to_json)
                                      .at_path("_links/update/href")
    end

    context "without view permission" do
      let(:permissions) { [] }

      it "returns not found" do
        get api_v3_paths.wiki_page(wiki_page.id)

        expect(last_response).to have_http_status(:not_found)
      end
    end
  end

  describe "GET /api/v3/projects/:id/wiki_pages" do
    it "returns only pages from the project wiki" do
      wiki_page
      get api_v3_paths.wiki_pages_by_project(project.id)

      expect(last_response).to have_http_status(:ok)
      expect(last_response.body).to be_json_eql(wiki_page.id.to_json).at_path("_embedded/elements/0/id")
    end
  end

  describe "POST /api/v3/wiki_pages" do
    it "creates a page in the linked project wiki" do
      wiki

      post api_v3_paths.wiki_pages,
           {
             title: "Created through API",
             text: { raw: "Content" },
             _links: { project: { href: api_v3_paths.project(project.id) } }
           }.to_json

      expect(last_response).to have_http_status(:created)
      expect(WikiPage.find_by(title: "Created through API")).to have_attributes(wiki: wiki, author: user)
    end

    context "when the user may only view the target wiki" do
      let(:permissions) { %i[view_wiki_pages] }

      it "does not create the page" do
        wiki

        post api_v3_paths.wiki_pages,
             {
               title: "Not allowed",
               text: { raw: "Content" },
               _links: { project: { href: api_v3_paths.project(project.id) } }
             }.to_json

        expect(last_response).to have_http_status(:forbidden)
        expect(WikiPage).not_to exist(title: "Not allowed")
      end
    end
  end

  describe "PATCH /api/v3/wiki_pages/:id" do
    it "updates the text when the lock version matches" do
      patch api_v3_paths.wiki_page(wiki_page.id),
            { text: { raw: "Updated text" }, lockVersion: wiki_page.lock_version }.to_json

      expect(last_response).to have_http_status(:ok)
      expect(last_response.body).to be_json_eql("Updated text".to_json).at_path("text/raw")
      expect(last_response.body).to be_json_eql((wiki_page.lock_version + 1).to_json).at_path("lockVersion")
      expect(wiki_page.reload.text).to eq("Updated text")
    end

    it "rejects a stale lock version" do
      stale_lock_version = wiki_page.lock_version
      wiki_page.update!(text: "Concurrent change")

      patch api_v3_paths.wiki_page(wiki_page.id),
            { text: { raw: "Overwrite" }, lockVersion: stale_lock_version }.to_json

      expect(last_response).to have_http_status(:conflict)
      expect(wiki_page.reload.text).to eq("Concurrent change")
    end

    context "with a project link to another project" do
      let(:other_project) { create(:project) }
      let!(:other_wiki) { create(:wiki, project: other_project) }
      let(:user) do
        create(:user, member_with_permissions: { project => %i[view_wiki_pages],
                                                 other_project => %i[view_wiki_pages edit_wiki_pages] })
      end

      it "does not move the page" do
        patch api_v3_paths.wiki_page(wiki_page.id),
              { lockVersion: wiki_page.lock_version,
                _links: { project: { href: api_v3_paths.project(other_project.id) } } }.to_json

        expect(last_response).to have_http_status(:unprocessable_content)
        expect(wiki_page.reload.wiki).to eq(wiki)
      end
    end
  end

  describe "PATCH and DELETE /api/v3/wiki_pages/:id" do
    it "updates the page with optimistic locking and deletes it",
       with_settings: { journal_aggregation_time_minutes: 0 } do
      previous_version = wiki_page.version

      patch api_v3_paths.wiki_page(wiki_page.id),
            { title: "Renamed", text: { raw: "Changed text" }, lockVersion: wiki_page.lock_version }.to_json

      expect(last_response).to have_http_status(:ok)
      expect(last_response.body).to be_json_eql((previous_version + 1).to_json).at_path("version")
      expect(wiki_page.reload.title).to eq("Renamed")

      delete api_v3_paths.wiki_page(wiki_page.id)

      expect(last_response).to have_http_status(:no_content)
      expect(WikiPage).not_to exist(wiki_page.id)
    end

    context "with descendants and no todo" do
      let!(:child) { create(:wiki_page, wiki:, parent: wiki_page) }

      it "returns an error requiring todo" do
        delete api_v3_paths.wiki_page(wiki_page.id)

        expect(last_response).to have_http_status(:unprocessable_content)
        expect(WikiPage).to exist(wiki_page.id)
      end
    end

    context "without manage_wiki on delete" do
      let(:permissions) { %i[view_wiki_pages edit_wiki_pages] }

      it "is forbidden" do
        delete api_v3_paths.wiki_page(wiki_page.id)

        expect(last_response).to have_http_status(:forbidden)
        expect(WikiPage).to exist(wiki_page.id)
      end
    end
  end

  describe "GET /api/v3/wiki_pages/:id/activities" do
    it "returns journals when permitted" do
      get api_v3_paths.wiki_page_activities(wiki_page.id)

      expect(last_response).to have_http_status(:ok)
    end

    context "without view_wiki_edits" do
      let(:permissions) { %i[view_wiki_pages] }

      it "is forbidden" do
        get api_v3_paths.wiki_page_activities(wiki_page.id)

        expect(last_response.status).to be_between(403, 404)
      end
    end
  end
end
