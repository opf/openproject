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

module ITSM
  class PortalConfiguration
    include ActiveModel::Model
    include ActiveModel::Attributes

    INPUT_FIELDS = %w[description location attachments].freeze
    RECEIPT_FIELDS = %w[subject status description location attachments priority].freeze

    attribute :enabled, :boolean, default: false
    attribute :inherit_settings, :boolean, default: false

    INPUT_FIELDS.each { |field| attribute "collect_#{field}", :boolean, default: true }
    RECEIPT_FIELDS.each { |field| attribute "show_#{field}", :boolean, default: -> { %w[subject status].include?(field) } }

    def self.for(variant)
      return new unless variant

      own = variant.itsm_portal_configuration
      inherited = own.nil? && !variant.is_default_variant?
      effective = inherited ? variant.type.default_variant.itsm_portal_configuration : own
      new((effective || {}).merge("inherit_settings" => inherited))
    end

    def enabled? = enabled

    def collects?(field)
      INPUT_FIELDS.include?(field) && public_send("collect_#{field}")
    end

    def visible?(field)
      RECEIPT_FIELDS.include?(field) && public_send("show_#{field}")
    end

    def settings_for(variant)
      return nil if inherit_settings && !variant.is_default_variant?

      attributes.except("inherit_settings")
    end

    def self.field_label(field)
      return I18n.t("itsm.service_portal.location") if field == "location"
      return I18n.t(:label_attachment_plural) if field == "attachments"

      WorkPackage.human_attribute_name(field)
    end
  end
end
