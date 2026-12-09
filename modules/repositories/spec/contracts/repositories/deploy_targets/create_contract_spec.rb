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

require "spec_helper"
require "contracts/shared/model_contract_shared_context"

RSpec.describe Repositories::DeployTargets::CreateContract do
  include_context "ModelContract shared context"

  let(:current_user) { build_stubbed(:admin) }
  let(:provider) { create(:repository_github_provider) }
  let(:deploy_target) do
    Repositories::DeployTarget.new(provider:, name: "Production", url: "https://openproject.example.com",
                                   repository: "owner/repository", api_key: "key")
  end
  let(:contract) { described_class.new(deploy_target, current_user) }

  it_behaves_like "contract is valid"

  context "when the user is not an admin" do
    let(:current_user) { build_stubbed(:user) }

    it_behaves_like "contract is invalid", base: :error_unauthorized
  end

  context "with a provider that does not support deploy targets" do
    let(:provider) { create(:repository_provider) }

    it_behaves_like "contract is invalid", provider: :invalid
  end

  context "without a provider" do
    let(:provider) { nil }

    it_behaves_like "contract is invalid", provider: :blank
  end

  context "without a name" do
    before { deploy_target.name = "" }

    it_behaves_like "contract is invalid", name: :blank
  end

  context "with an invalid URL" do
    before { deploy_target.url = "not a url" }

    it_behaves_like "contract is invalid", url: :url
  end

  context "with a repository that is not in the form owner/name" do
    before { deploy_target.repository = "repository" }

    it_behaves_like "contract is invalid", repository: :invalid
  end

  context "without an API key" do
    before { deploy_target.api_key = "" }

    it_behaves_like "contract is invalid", api_key: :blank
  end

  context "with the URL and repository of another deploy target of the provider" do
    before do
      create(:repository_deploy_target, provider:, url: "https://openproject.example.com/", repository: "owner/repository")
    end

    it_behaves_like "contract is invalid", url: :taken
  end

  context "with the URL of a deploy target for another repository" do
    before do
      create(:repository_deploy_target, provider:, url: "https://openproject.example.com", repository: "owner/other")
    end

    it_behaves_like "contract is valid"
  end
end
