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

module LlmConnections
  module InferenceProviders
    class FormFooterComponent < ApplicationComponent
      include OpPrimer::ComponentHelpers
      include OpTurbo::Streamable

      # Only the footer swapped in by Turbo Stream offers the unverified save: the
      # typed values stay in place there, while a page rendered anew loses them.
      def save_anyway?
        options[:offer_unverified] && model.probe_failed? && model.may_save_unverified? && model.errors.size == 1
      end

      private

      def warning
        I18n.t("admin.inference_providers.form.unverified_warning", reason: model.errors.full_messages.first)
      end

      def label
        if save_anyway?
          I18n.t("admin.inference_providers.form.save_anyway")
        elsif model.persisted?
          I18n.t("admin.inference_providers.form.validate_and_save")
        else
          I18n.t(:button_create)
        end
      end
    end
  end
end
