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

RSpec.describe OpenProject::Authentication::Strategies::Warden::Session do
  let(:session_data) { { "user_id" => user_id, "updated_at" => Time.current } }
  let(:environment) { Rack::MockRequest.env_for("/api/v3/users/me").merge("rack.session" => session_data) }
  let(:strategy) { described_class.new(environment) }

  before do
    strategy.authenticate!
  end

  context "with an active user" do
    let(:user) { create(:user) }
    let(:user_id) { user.id }

    it "authenticates the user" do
      expect(strategy.result).to eq(:success)
      expect(strategy.user).to eq(user)
      expect(environment).not_to have_key(described_class::STALE_SESSION_KEY)
    end
  end

  context "without a user in the session" do
    let(:user_id) { nil }

    it "authenticates the anonymous user" do
      expect(strategy.result).to eq(:success)
      expect(strategy.user).to eq(User.anonymous)
      expect(environment).not_to have_key(described_class::STALE_SESSION_KEY)
    end
  end

  context "with a locked user" do
    let(:user) { create(:user, :locked) }
    let(:user_id) { user.id }

    it "authenticates the anonymous user and marks the session as stale" do
      expect(strategy.result).to eq(:success)
      expect(strategy.user).to eq(User.anonymous)
      expect(environment[described_class::STALE_SESSION_KEY]).to be(true)
    end
  end

  context "with a deleted user" do
    let(:user_id) { create(:user).tap(&:destroy!).id }

    it "authenticates the anonymous user and marks the session as stale" do
      expect(strategy.result).to eq(:success)
      expect(strategy.user).to eq(User.anonymous)
      expect(environment[described_class::STALE_SESSION_KEY]).to be(true)
    end
  end
end
