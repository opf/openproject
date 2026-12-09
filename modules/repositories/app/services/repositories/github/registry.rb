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

module Repositories::Github
  Registry = Dry::Core::Container::Namespace.new("github") do
    register(:provider, Repositories::GithubProvider)

    namespace("components") do
      register(:setup_wizard, Repositories::Providers::SetupWizard)

      register(:general_information, Repositories::Admin::GeneralInfoComponent)
      register(:webhook_user, Repositories::Admin::WebhookUserInfoComponent)
      register(:webhook, Repositories::Admin::WebhookInfoComponent)
      register(:api_token, Repositories::Admin::APITokenInfoComponent)

      namespace("forms") do
        register(:general_information, Repositories::Admin::Forms::GeneralInfoFormComponent)
        register(:webhook_user, Repositories::Admin::Forms::WebhookUserFormComponent)
        register(:webhook, Repositories::Admin::Forms::WebhookFormComponent)
        register(:api_token, Repositories::Admin::Forms::APITokenFormComponent)
      end
    end

    namespace("queries") do
      register(:commit_contained, Repositories::Github::Queries::CommitContained)
    end

    namespace("contracts") do
      register(:create, Repositories::GithubProviders::CreateContract)
      register(:update, Repositories::GithubProviders::UpdateContract)
    end

    namespace("urls") do
      register(:default, "https://github.com")
      register(:example, "https://github.com")
    end
  end
end
