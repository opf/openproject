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
# along with this program; if not, write to the Free Software
# Foundation, Inc., 51 Franklin Street, Fifth Floor, Boston, MA 02110-1301, USA.
#
# See COPYRIGHT and LICENSE files for more details.
#++

require "rails_helper"

RSpec.describe "GET work packages list export", type: :rails_request do
  let(:project) { create(:project) }
  let(:query_owner) { create(:user) }
  let(:permissions) { %i[view_work_packages export_work_packages] }
  let!(:export_setting) do
    ExportSetting.create!(query:, format: "csv", settings: { show_descriptions: "false" })
  end

  current_user do
    create(:user, member_with_permissions: { project => permissions })
  end

  before do
    get "/projects/#{project.identifier}/work_packages.csv",
        params: { query_id: query.id, save_export_settings: true, show_descriptions: true },
        headers: { "Accept" => "text/csv" }
  end

  context "when saving export settings for a public query" do
    let(:query) { create(:public_query, project:, user: query_owner) }

    context "with the permission to manage public queries" do
      let(:permissions) { %i[view_work_packages export_work_packages manage_public_queries] }

      it "saves the export settings" do
        expect(export_setting.reload.settings[:show_descriptions]).to eq("true")
      end
    end

    context "without the permission to manage public queries" do
      it "still schedules the export" do
        expect(response).to have_http_status(:redirect)
      end

      it "leaves the export settings unchanged" do
        expect(export_setting.reload.settings[:show_descriptions]).to eq("false")
      end
    end
  end

  context "when saving export settings for the user's own private query" do
    let(:query) { create(:private_query, project:, user: current_user) }

    context "with the permission to save queries" do
      let(:permissions) { %i[view_work_packages export_work_packages save_queries] }

      it "saves the export settings" do
        expect(export_setting.reload.settings[:show_descriptions]).to eq("true")
      end
    end

    context "without the permission to save queries" do
      it "still schedules the export" do
        expect(response).to have_http_status(:redirect)
      end

      it "leaves the export settings unchanged" do
        expect(export_setting.reload.settings[:show_descriptions]).to eq("false")
      end
    end
  end

  context "when saving export settings for another user's private query" do
    let(:query) { create(:private_query, project:, user: query_owner) }

    it "responds with a 404" do
      expect(response).to have_http_status(:not_found)
    end

    it "leaves the export settings unchanged" do
      expect(export_setting.reload.settings[:show_descriptions]).to eq("false")
    end
  end
end
