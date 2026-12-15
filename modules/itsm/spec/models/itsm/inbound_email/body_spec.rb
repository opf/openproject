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
require_module_spec_helper

RSpec.describe ITSM::InboundEmail::Body do
  subject(:body) { described_class.new(Mail.new(body: text)) }

  let(:text) { "It works again.\n\nOn Fri, Help desk wrote:\n> we have received your request.\n> Regards" }

  it "removes the quote and the line introducing it from the reply" do
    expect(body.reply_text).to eq("It works again.")
  end

  it "keeps the quote in the full text" do
    expect(body.text).to eq(text)
  end

  context "with blank lines between the introduction and the quote" do
    let(:text) { "It works again.\n\nOn Fri, Help desk wrote:\n\n \n> we have received your request." }

    it "removes them too" do
      expect(body.reply_text).to eq("It works again.")
    end
  end

  context "with an introduction in another language" do
    let(:text) { "Geht wieder.\n\nAm 20.11.26 um 15:44 schrieb Help desk:\n> Wir haben Ihre Anfrage erhalten." }

    it "removes it, as only the colon at its end is checked" do
      expect(body.reply_text).to eq("Geht wieder.")
    end
  end

  context "without an introduction" do
    let(:text) { "It works again.\n\n> we have received your request." }

    it "removes the quote" do
      expect(body.reply_text).to eq("It works again.")
    end
  end

  context "with a line before the quote that does not end in a colon" do
    let(:text) { "It works again, see below\n> we have received your request." }

    it "keeps that line" do
      expect(body.reply_text).to eq("It works again, see below")
    end
  end

  context "with an indented, nested quote" do
    let(:text) { "It works again.\n\nOn Fri, Help desk wrote:\n  > we have received your request.\n  >> My printer is broken." }

    it "removes it as one quote" do
      expect(body.reply_text).to eq("It works again.")
    end
  end

  context "with answers between several quotes" do
    let(:text) { "You asked:\n\n> Which floor?\n\n2nd floor.\n\n> Which model?\n\nHP LaserJet." }

    it "keeps the quotes, as the answers need them" do
      expect(body.reply_text).to eq(text)
    end
  end
end
