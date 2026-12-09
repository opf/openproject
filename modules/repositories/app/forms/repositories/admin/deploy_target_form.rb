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

module Repositories::Admin
  class DeployTargetForm < ApplicationForm
    form do |f|
      f.text_field(name: :name, label: attribute_name(:name), required: true, input_width: :large)
      f.text_field(
        name: :url,
        label: attribute_name(:url),
        caption: I18n.t("repositories.admin.deploy_targets.url_caption"),
        placeholder: "https://openproject.example.com",
        required: true,
        input_width: :large
      )
      f.text_field(
        name: :repository,
        label: attribute_name(:repository),
        caption: I18n.t("repositories.admin.deploy_targets.repository_caption"),
        placeholder: "owner/repository",
        required: true,
        input_width: :large
      )
      f.text_field(
        name: :api_key,
        label: attribute_name(:api_key),
        caption: I18n.t("repositories.admin.deploy_targets.api_key_caption"),
        type: :password,
        autocomplete: "off",
        value: nil,
        required: true,
        input_width: :large
      )
    end

    private

    def attribute_name(attribute) = Repositories::DeployTarget.human_attribute_name(attribute)
  end
end
