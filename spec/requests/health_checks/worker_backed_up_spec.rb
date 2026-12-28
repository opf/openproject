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

RSpec.describe "Worker backlog health check", type: :rails_request do
  it "returns OK when no jobs are overdue" do
    get "/health_checks/worker_backed_up.json"

    expect(response).to have_http_status(:ok)
    expect(response.parsed_body.dig("worker_backed_up", "success")).to be(true)
  end

  context "with an overdue job" do
    before do
      GoodJob::Job.create!(scheduled_at: 1.hour.ago)
    end

    it "returns an error for the standalone text check" do
      get "/health_checks/worker_backed_up"

      expect(response).to have_http_status(:internal_server_error)
      expect(response.body).to include("worker_backed_up: FAILED")
      expect(response.body).not_to include("(OPTIONAL)")
    end

    it "returns an error for the standalone JSON check" do
      get "/health_checks/worker_backed_up.json"

      expect(response).to have_http_status(:internal_server_error)
      expect(response.parsed_body.dig("worker_backed_up", "success")).to be(false)
    end

    %w[/health_checks/full /health_checks/all /okcomputer/all].each do |path|
      it "reports the backlog without failing #{path}" do
        GoodJob::Process.create!

        get "#{path}.json"

        expect(response).to have_http_status(:ok)
        expect(response.parsed_body.dig("worker_backed_up", "success")).to be(false)
      end
    end
  end
end
