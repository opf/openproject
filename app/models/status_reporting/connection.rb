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

module StatusReporting
  class Connection < ApplicationRecord
    self.table_name = "status_reporting_connections"

    has_one :oauth_client, as: :integration, inverse_of: :integration, dependent: :destroy, autosave: true
    has_many :health_reports, as: :subject, dependent: :delete_all

    normalizes :url, with: ->(value) { value.strip.chomp("/") }

    validates :name, presence: true, uniqueness: true, length: { maximum: 255 }
    validates :url, presence: true, length: { maximum: 2048 }
    validates :client_id, presence: true, length: { maximum: 255 }
    validates :client_secret, presence: true, length: { maximum: 255 }
    validate :validate_url

    before_update :invalidate_authorizations, if: :oauth_configuration_changed?

    def self.redirect_uri
      Rails.application.root_url.chomp("/") + Rails.application.routes.url_helpers.status_reporting_oauth_callback_path
    end

    def self.secret_encryptor
      key = Rails.application.key_generator.generate_key("status_reporting:oauth_client_secret:v1", 32)
      ActiveSupport::MessageEncryptor.new(key, cipher: "aes-256-gcm", serializer: :message_pack)
    end

    def client_id
      oauth_client&.client_id
    end

    def client_id=(value)
      (oauth_client || build_oauth_client).client_id = value
    end

    def client_secret
      return if encrypted_client_secret.blank?

      self.class.secret_encryptor.decrypt_and_verify(encrypted_client_secret)
    end

    def client_secret=(value)
      return if value.blank?

      self.encrypted_client_secret = self.class.secret_encryptor.encrypt_and_sign(value)
    end

    def oauth_configuration
      OAuthConfiguration.new(self)
    end

    def connected?(user)
      OAuthClients::TokenFetcher.new(user:).connected?(oauth_client:)
    end

    def authorization_path(destination_url:)
      Rails.application.routes.url_helpers.status_reporting_oauth_authorize_path(id: id, destination_url:)
    end

    def authorization_fingerprint
      Digest::SHA256.hexdigest([url, client_id, encrypted_client_secret].to_json)
    end

    def endpoint(path)
      "#{url}#{path}"
    end

    private

    def validate_url
      return if url.blank?

      uri = URI.parse(url)
      errors.add(:url, :invalid) unless valid_endpoint?(uri)
    rescue URI::InvalidURIError
      errors.add(:url, :invalid)
    end

    def valid_endpoint?(uri)
      secure_scheme = uri.is_a?(URI::HTTPS) || (Rails.env.local? && uri.is_a?(URI::HTTP))
      secure_scheme && uri.host.present? && [uri.userinfo, uri.query, uri.fragment].none?
    end

    def oauth_configuration_changed?
      will_save_change_to_url? || will_save_change_to_encrypted_client_secret? || oauth_client.will_save_change_to_client_id?
    end

    def invalidate_authorizations
      oauth_client.oauth_client_tokens.delete_all
      oauth_client.remote_identities.delete_all
      health_reports.delete_all
    end
  end
end
