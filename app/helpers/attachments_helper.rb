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

module AttachmentsHelper
  include CustomElementHelper

  def to_utf8_for_attachments(str)
    forced_str = str.dup
    forced_str.force_encoding("UTF-8")
    return forced_str if forced_str.valid_encoding?

    str.encode("UTF-8", invalid: :replace, undef: :replace, replace: "") # better replace: '?'
  end

  ##
  # List attachments outside the edit form
  # allowing immediate removal or addition of attachments
  #
  # Within ckeditor-augmented-textarea-form, this attachment list is added automatically
  # when a resource is added.
  def list_attachments(resource, options = {})
    inputs = options.fetch(:inputs, {})
      .transform_keys { |key| key.to_s.underscore.to_sym }
      .reverse_merge(resource: resource.to_json, allow_uploading: false, destroy_immediately: true)

    custom_element_tag.opce_attachments(**inputs, **options.except(:inputs))
  end
end
