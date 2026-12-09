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

module Repositories
  class Provider < ApplicationRecord
    self.table_name = "repository_providers"

    has_many :branches, dependent: :destroy
    has_many :commits, dependent: :destroy
    has_many :deploy_targets, dependent: :destroy
    has_many :issues, dependent: :destroy
    has_many :merge_requests, dependent: :destroy
    has_many :pipelines, dependent: :destroy
    has_many :users, dependent: :destroy

    store_attribute :options, :url, :string
    store_attribute :options, :webhook_user_id, :integer

    validates :name, presence: true, uniqueness: true, length: { maximum: 255 }

    class << self
      def registry_prefix = raise SubclassResponsibilityError
      def icon = nil
      def supports_deploy_targets? = false

      def for_web_url(url)
        all.find { UrlTools.same_base_path?(base: it.url, url: url) }
      end
    end

    # The webhook user is optional. Storing the key even for a blank user records that an admin chose
    # not to restrict the user, which the setup wizard uses to tell a skipped step from a pending one.
    def webhook_user_id=(value)
      super
      options["webhook_user_id"] = webhook_user_id
    end

    def webhook_user_configured? = options.key?("webhook_user_id")

    def webhook_user
      ::User.find_by(id: webhook_user_id) if webhook_user_id
    end

    delegate :registry_prefix, :supports_deploy_targets?, to: :class

    def to_s = registry_prefix

    def registry_entry(registry_path) = Adapters::Registry.resolve("#{registry_prefix}.#{registry_path}")

    def resolve(registry_path, **init_options) = registry_entry(registry_path).new(model: self, **init_options)
  end
end
