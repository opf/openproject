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

RSpec.describe "Resized images in a work package description", :js do
  let(:user) { create(:admin) }
  let(:project) { create(:project) }
  let(:work_package) { create(:work_package, project:) }
  let(:image) do
    create(:attached_picture,
           container: work_package,
           content_type: "image/png",
           file: FileHelpers.mock_uploaded_file(name: "image.png",
                                                content_type: "image/png",
                                                content: File.binread("spec/fixtures/files/image.png"),
                                                binary: true))
  end
  let(:wp_page) { Pages::PrimerizedSplitWorkPackage.new(work_package, project) }

  before do
    work_package.update_column(
      :description,
      %(<img class="image_resized" src="/api/v3/attachments/#{image.id}/content" width="1490" height="300">)
    )
    login_as user
    wp_page.visit!
    wp_page.ensure_page_loaded
  end

  it "keeps the aspect ratio when the stored width does not fit the column" do
    img = page.find(".inline-edit--display-field.description img")
    wait_for { img.evaluate_script("this.naturalWidth") }.to eq 149

    width, height = img.evaluate_script("[this.getBoundingClientRect().width, this.getBoundingClientRect().height]")

    expect(width).to be < 1490
    expect(height).to be_within(2).of(width * 300 / 1490)
  end
end
