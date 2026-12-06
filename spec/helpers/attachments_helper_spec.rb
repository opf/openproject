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

require "rails_helper"

RSpec.describe AttachmentsHelper do
  let(:resource) { { id: 1 } }

  def render_list(**)
    Capybara.string(helper.list_attachments(resource, **))
  end

  it "renders the attachments element with the helper defaults" do
    expect(render_list).to have_element "opce-attachments", "allow-uploading": "false", "destroy-immediately": ""
  end

  it "normalizes camelCase input keys" do
    expect(render_list(inputs: { allowRemoval: false }))
      .to have_element "opce-attachments", "allow-removal": "false"
  end

  it "lets inputs override the helper defaults regardless of key casing" do
    expect(render_list(inputs: { allowUploading: true }))
      .to have_element "opce-attachments", "allow-uploading": ""
  end

  it "leaves the given options untouched" do
    options = { inputs: { allowRemoval: false }, class: "x" }

    helper.list_attachments(resource, options)

    expect(options).to eq(inputs: { allowRemoval: false }, class: "x")
  end
end
