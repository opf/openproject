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

RSpec.describe OpenProject::InplaceEdit::SystemArguments do
  let(:arguments) { { truncated: true, rich_text_options: { macros: "wiki" } } }

  describe ".verify" do
    it "returns the signed arguments with deeply symbolized keys" do
      expect(described_class.verify(described_class.sign(arguments)))
        .to eq(truncated: true, rich_text_options: { macros: "wiki" })
    end

    it "can sign the verified arguments again after nested options were added" do
      verified = described_class.verify(described_class.sign(arguments))
      verified[:rich_text_options][:macros] = "none"

      expect(described_class.verify(described_class.sign(verified)))
        .to eq(truncated: true, rich_text_options: { macros: "none" })
    end

    it "returns an empty hash for a tampered token" do
      token = described_class.sign(arguments)

      expect(described_class.verify("#{token}x")).to eq({})
    end

    it "returns an empty hash for unsigned JSON" do
      expect(described_class.verify({ attribute: "destroy" }.to_json)).to eq({})
    end

    it "returns an empty hash for nil" do
      expect(described_class.verify(nil)).to eq({})
    end

    it "returns an empty hash for nested parameters" do
      expect(described_class.verify(ActionController::Parameters.new(attribute: "destroy"))).to eq({})
    end
  end
end
