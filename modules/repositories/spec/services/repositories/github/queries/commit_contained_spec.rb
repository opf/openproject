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
# Foundation, Inc., 51 Franklin Street, Fifth Floor, Boston, MA  02110-1301, USA.
#
# See COPYRIGHT and LICENSE files for more details.
#++

require "spec_helper"
require_relative "../../../../support/shared_examples/commit_contained_query"

RSpec.describe Repositories::Github::Queries::CommitContained, :webmock do
  subject(:result) { described_class.new(model: provider).call(input_data:) }

  let(:input_data) { Repositories::Adapters::Input::CommitContained.new(repository: "opf/openproject", commit:, head:) }

  let(:provider) { create(:repository_github_provider) }
  let(:commit) { "576e25f7befffa5fc02a4311704e9894a5c9bdd4" }
  let(:head) { "663f3a128aef9c0b031cbd59bb6f740ee50130a7" }
  let(:request_url) { "https://api.github.com/repos/opf/openproject/compare/#{commit}...#{head}?per_page=1" }
  let(:response_status) { 200 }
  let(:response_body) { { status: "ahead", ahead_by: 3, behind_by: 0 } }

  let!(:request) do
    stub_request(:get, request_url).to_return(status: response_status, body: response_body.to_json,
                                              headers: { "Content-Type" => "application/json" })
  end

  it_behaves_like "repository adapter: commit_contained query"

  context "when the head is ahead of the commit" do
    it { expect(result.value!).to be(true) }
  end

  context "when the head is the commit" do
    let(:response_body) { { status: "identical", ahead_by: 0, behind_by: 0 } }

    it { expect(result.value!).to be(true) }
  end

  context "when the head is behind the commit" do
    let(:response_body) { { status: "behind", ahead_by: 0, behind_by: 2 } }

    it { expect(result.value!).to be(false) }
  end

  context "when the head diverged from the commit" do
    let(:response_body) { { status: "diverged", ahead_by: 1, behind_by: 2 } }

    it { expect(result.value!).to be(false) }
  end

  context "when GitHub does not know the commit" do
    let(:response_status) { 404 }
    let(:response_body) { { message: "Not Found" } }

    it { expect(result.failure.code).to eq(:not_found) }
  end

  context "when the access token is not accepted" do
    let(:response_status) { 401 }
    let(:response_body) { { message: "Bad credentials" } }

    it { expect(result.failure.code).to eq(:unauthorized) }
  end

  context "when GitHub fails" do
    let(:response_status) { 500 }
    let(:response_body) { {} }

    it { expect(result.failure.code).to eq(:request_failed) }
  end

  context "when GitHub responds with something that is not JSON" do
    let!(:request) do
      stub_request(:get, request_url).to_return(status: 200, body: "<html>", headers: { "Content-Type" => "text/html" })
    end

    it { expect(result.failure.code).to eq(:invalid_response) }
  end

  context "when GitHub responds with broken JSON" do
    let!(:request) do
      stub_request(:get, request_url).to_return(status: 200, body: "{", headers: { "Content-Type" => "application/json" })
    end

    it { expect(result.failure.code).to eq(:invalid_response) }
  end

  context "when GitHub cannot be reached" do
    let!(:request) { stub_request(:get, request_url).to_timeout }

    it { expect(result.failure.code).to eq(:connection_error) }
  end

  it "requests a fixed API version" do
    result
    expect(request.with(headers: { "Accept" => "application/vnd.github+json",
                                   "X-GitHub-Api-Version" => "2022-11-28" })).to have_been_made
  end

  context "with an API token" do
    let(:provider) { create(:repository_github_provider, api_token: "pat_42") }

    it "authenticates the request" do
      result
      expect(request.with(headers: { "Authorization" => "Bearer pat_42" })).to have_been_made
    end
  end

  context "with a GitHub Enterprise server" do
    let(:provider) { create(:repository_github_provider, url: "https://github.example.com") }
    let(:request_url) { "https://github.example.com/api/v3/repos/opf/openproject/compare/#{commit}...#{head}?per_page=1" }

    it "uses the API of that server" do
      expect(result.value!).to be(true)
    end
  end
end
