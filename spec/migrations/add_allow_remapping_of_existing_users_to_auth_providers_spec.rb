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
require Rails.root.join("db/migrate/20261209160000_add_allow_remapping_of_existing_users_to_auth_providers.rb")

RSpec.describe AddAllowRemappingOfExistingUsersToAuthProviders, type: :model do
  let(:migration) { described_class.new }
  let!(:provider) { create(:oidc_provider) }

  before do
    ActiveRecord::Migration.suppress_messages { migration.migrate(:down) }
    AuthProvider.reset_column_information
  end

  subject(:migrate) do
    ActiveRecord::Migration.suppress_messages { migration.migrate(:up) }
    AuthProvider.reset_column_information
  end

  def remapping_allowed?
    AuthProvider.where(id: provider.id).pick(:allow_remapping_of_existing_users)
  end

  context "with remapping allowed globally", with_settings: { oauth_allow_remapping_of_existing_users?: true } do
    it "allows remapping for the existing provider" do
      migrate

      expect(remapping_allowed?).to be true
    end

    it "does not allow remapping for a provider created afterwards" do
      migrate

      expect(create(:saml_provider).allow_remapping_of_existing_users).to be false
    end
  end

  context "with remapping not allowed globally", with_settings: { oauth_allow_remapping_of_existing_users?: false } do
    it "does not allow remapping for the existing provider" do
      migrate

      expect(remapping_allowed?).to be false
    end
  end
end
