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

RSpec.describe Repositories::Provider do
  describe "#webhook_user_configured?" do
    let(:provider) { create(:repository_provider) }

    it "is false before a webhook user was chosen" do
      expect(provider).not_to be_webhook_user_configured
    end

    it "is true after explicitly choosing no webhook user" do
      provider.update!(webhook_user_id: "")

      expect(provider.reload).to be_webhook_user_configured
      expect(provider.webhook_user_id).to be_nil
    end

    it "is true after choosing a webhook user" do
      provider.update!(webhook_user_id: "42")

      expect(provider.reload).to be_webhook_user_configured
      expect(provider.webhook_user_id).to eq(42)
    end
  end
end
