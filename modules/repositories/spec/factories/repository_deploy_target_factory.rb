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

FactoryBot.define do
  factory :repository_deploy_target, class: "Repositories::DeployTarget" do
    provider factory: :repository_github_provider
    type { "OpenProject" }
    repository { "opf/openproject" }
    sequence(:name) { |n| "OpenProject #{n}" }
    sequence(:url) { |n| "https://openproject-#{n}.example.com" }
    api_key { "secret-api-key" }
  end

  factory :repository_deploy_status_check, class: "Repositories::DeployStatusCheck" do
    deploy_target factory: :repository_deploy_target
    merge_request { association :repository_merge_request, provider: deploy_target.provider }
    core_sha { nil }
    deployed_at { nil }
  end
end
