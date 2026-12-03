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

RSpec.describe Repositories::Github::HookHandler do
  subject(:process) { described_class.new.process("github", request, params, user) }

  let(:request) { Struct.new(:env, :raw_post).new(environment, raw_post) }
  let(:environment) { { "HTTP_X_GITHUB_EVENT" => event, "HTTP_X_GITHUB_DELIVERY" => "delivery-id" } }
  let(:raw_post) { payload.to_json }
  let(:params) { ActionController::Parameters.new(payload:) }
  let(:payload) { { "action" => "opened", "repository" => { "html_url" => repository_url } } }

  let(:event) { "pull_request" }
  let(:repository_url) { "https://github.com/owner/repo" }
  let(:webhook_secret) { nil }
  let(:webhook_user_id) { nil }
  let!(:provider) { create(:repository_github_provider, webhook_secret:, webhook_user_id:) }
  let(:user) { build_stubbed(:user) }

  before { allow(OpenProject::Notifications).to receive(:send) }

  it "sends a notification enriched with the user and the provider" do
    expect(process).to eq(200)
    expect(OpenProject::Notifications).to have_received(:send).with(
      :"github.pull_request",
      payload.merge("open_project_user_id" => user.id, "repository_provider_id" => provider.id)
    )
  end

  %w[check_run issue_comment].each do |other_event|
    context "with a #{other_event} event" do
      let(:event) { other_event }

      it "sends a notification for it" do
        expect(process).to eq(200)
        expect(OpenProject::Notifications).to have_received(:send).with(:"github.#{other_event}", anything)
      end
    end
  end

  context "with an unsupported event" do
    let(:event) { "deployment" }

    it "returns 404 without sending a notification" do
      expect(process).to eq(404)
      expect(OpenProject::Notifications).not_to have_received(:send)
    end
  end

  context "with a repository of an unknown GitHub instance" do
    let(:repository_url) { "https://github.example.com/owner/repo" }

    it "returns 404 without sending a notification" do
      expect(process).to eq(404)
      expect(OpenProject::Notifications).not_to have_received(:send)
    end
  end

  context "with a GitLab provider for the same URL" do
    let!(:provider) { create(:repository_provider, url: "https://github.com") }

    it "returns 404" do
      expect(process).to eq(404)
    end
  end

  context "without a user" do
    let(:user) { nil }

    it "returns 403" do
      expect(process).to eq(403)
    end
  end

  context "with a configured webhook secret" do
    let(:webhook_secret) { "s3cret" }

    context "and a valid signature" do
      let(:environment) do
        super().merge("HTTP_X_HUB_SIGNATURE_256" => "sha256=#{OpenSSL::HMAC.hexdigest('SHA256', 's3cret', raw_post)}")
      end

      it "returns 200" do
        expect(process).to eq(200)
      end
    end

    context "and a signature made with another secret" do
      let(:environment) do
        super().merge("HTTP_X_HUB_SIGNATURE_256" => "sha256=#{OpenSSL::HMAC.hexdigest('SHA256', 'other', raw_post)}")
      end

      it "returns 403 without sending a notification" do
        expect(process).to eq(403)
        expect(OpenProject::Notifications).not_to have_received(:send)
      end
    end

    context "and no signature" do
      it "returns 403" do
        expect(process).to eq(403)
      end
    end
  end

  context "with a configured webhook user" do
    let(:other_user) { create(:user) }
    let(:webhook_user_id) { other_user.id }

    it "rejects requests of other users" do
      expect(process).to eq(403)
    end

    context "when the request is made by the webhook user" do
      let(:user) { other_user }

      it "returns 200" do
        expect(process).to eq(200)
      end
    end
  end

  context "with a ping" do
    let(:event) { "ping" }

    it "returns 200 without sending a notification" do
      expect(process).to eq(200)
      expect(OpenProject::Notifications).not_to have_received(:send)
    end

    context "with an invalid signature" do
      let(:webhook_secret) { "s3cret" }

      it "returns 403" do
        expect(process).to eq(403)
      end
    end

    context "when it comes from an organization webhook without a repository" do
      let(:payload) { { "zen" => "Keep it logically awesome.", "organization" => { "login" => "owner" } } }

      it "returns 200" do
        expect(process).to eq(200)
      end
    end
  end
end
