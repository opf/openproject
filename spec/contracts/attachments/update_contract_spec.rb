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
require "contracts/shared/model_contract_shared_context"

RSpec.describe Attachments::UpdateContract do
  include_context "ModelContract shared context"

  let(:current_user) { build_stubbed(:user) }
  let(:container) { build_stubbed(:work_package) }
  let(:attachment) { build_stubbed(:attachment, container:) }
  let(:contract) { described_class.new attachment, current_user }
  let(:deletable) { true }

  before do
    allow(attachment).to receive(:stored_filename).and_return("screenshot.png")
    allow(container).to receive(:attachments_deletable?).with(current_user).and_return(deletable)
  end

  context "when changing the display name" do
    before { attachment.display_name = display_name }

    context "with the same extension" do
      let(:display_name) { "login-error.png" }

      it_behaves_like "contract is valid"
    end

    context "with the extension in another case" do
      let(:display_name) { "login-error.PNG" }

      it_behaves_like "contract is valid"
    end

    context "with another extension" do
      let(:display_name) { "login-error.html" }

      it_behaves_like "contract is invalid", display_name: :extension_changed
    end

    context "without an extension" do
      let(:display_name) { "login-error" }

      it_behaves_like "contract is invalid", display_name: :extension_changed
    end

    context "with a blank name" do
      let(:display_name) { "  " }

      it_behaves_like "contract is invalid", display_name: :blank
    end

    context "with a name that is too long" do
      let(:display_name) { "#{'a' * 252}.png" }

      it_behaves_like "contract is invalid", display_name: :too_long
    end

    context "without permission to delete the attachment" do
      let(:deletable) { false }
      let(:display_name) { "login-error.png" }

      it_behaves_like "contract user is unauthorized"
    end
  end

  context "when resetting the display name" do
    let(:attachment) { build_stubbed(:attachment, container:, display_name: "login-error.png") }

    before { attachment.display_name = nil }

    it_behaves_like "contract is valid"
  end

  context "when changing the description" do
    before { attachment.description = "Error shown after the login" }

    it_behaves_like "contract is valid"

    context "without permission to delete the attachment" do
      let(:deletable) { false }

      it_behaves_like "contract user is unauthorized"
    end
  end

  context "when changing another attribute" do
    before { attachment.downloads = 42 }

    it_behaves_like "contract is invalid", downloads: :error_readonly
  end
end
