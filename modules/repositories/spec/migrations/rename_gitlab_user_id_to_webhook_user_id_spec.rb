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
require Rails.root.join("modules/repositories/db/migrate/20261202100000_rename_gitlab_user_id_to_webhook_user_id")

RSpec.describe RenameGitlabUserIdToWebhookUserId, type: :model do
  def migrate(direction)
    ActiveRecord::Migration.suppress_messages { described_class.migrate(direction) }
  end

  def create_provider(type, options)
    create(:repository_provider).tap do |provider|
      provider.update_columns(type:, options: { "url" => "https://example.com" }.merge(options))
    end
  end

  let!(:with_user) { create_provider("Repositories::GitlabProvider", "gitlab_user_id" => 42) }
  let!(:with_any_user) { create_provider("Repositories::GitlabProvider", "gitlab_user_id" => nil) }
  let!(:not_configured) { create_provider("Repositories::GitlabProvider", {}) }
  let!(:github) { create_provider("Repositories::GithubProvider", "gitlab_user_id" => 7) }

  def options_of(provider) = Repositories::Provider.where(id: provider.id).pick(:options)

  it "renames the key of GitLab providers, keeping its value" do
    migrate(:up)

    expect(options_of(with_user)).to eq("url" => "https://example.com", "webhook_user_id" => 42)
  end

  it "keeps an explicitly blank webhook user configured" do
    migrate(:up)

    expect(options_of(with_any_user)).to eq("url" => "https://example.com", "webhook_user_id" => nil)
  end

  it "does not add the key to GitLab providers without a configured webhook user" do
    migrate(:up)

    expect(options_of(not_configured)).to eq("url" => "https://example.com")
  end

  it "does not touch other providers" do
    migrate(:up)

    expect(options_of(github)).to eq("url" => "https://example.com", "gitlab_user_id" => 7)
  end

  it "restores the old key on rollback" do
    migrate(:up)
    migrate(:down)

    expect(options_of(with_user)).to eq("url" => "https://example.com", "gitlab_user_id" => 42)
    expect(options_of(with_any_user)).to eq("url" => "https://example.com", "gitlab_user_id" => nil)
    expect(options_of(not_configured)).to eq("url" => "https://example.com")
  end
end
