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

RSpec.describe "Work packages list export permission", type: :rails_request do
  let(:project) { create(:project) }
  let(:other_project) { create(:project) }
  let(:project_permissions) { %i[view_work_packages] }

  current_user do
    create(:user, member_with_permissions: { project => project_permissions,
                                             other_project => %i[view_work_packages export_work_packages] })
  end

  context "without the export permission in the requested project" do
    %w[csv xls pdf atom].each do |format|
      it "denies the #{format} export even though another project grants it" do
        get "/projects/#{project.identifier}/work_packages.#{format}"

        expect(response).to have_http_status(:forbidden)
      end
    end
  end

  context "with the export permission in the requested project" do
    let(:project_permissions) { %i[view_work_packages export_work_packages] }

    it "schedules the csv export" do
      get "/projects/#{project.identifier}/work_packages.csv"

      expect(response).to have_http_status(:redirect)
    end

    it "renders the atom feed" do
      get "/projects/#{project.identifier}/work_packages.atom"

      expect(response).to have_http_status(:ok)
    end
  end

  context "when exporting the global work packages list" do
    it "allows the export with the export permission in any project" do
      get "/work_packages.csv"

      expect(response).to have_http_status(:redirect)
    end
  end
end
