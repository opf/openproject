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

RSpec.describe ApplicationMailer do
  describe "cleanup_text_part_newlines" do
    let(:user) { build_stubbed(:user) }
    let(:text) { "\n\n\n  foo  \n\n\n  bar  \n\n  baz  \n\n\n\n--\n\n\n" }
    let(:stripped) { "  foo  \n\n\n  bar  \n\n  baz  \n\n\n\n--\n" }
    let(:formats) { %i[html text] }

    before do
      body = text
      stub_const("TestMailer", Class.new(described_class) do
        define_method(:test) do |to, formats|
          mail(to:, subject: "Test") do |format|
            format.html { render html: body } if formats.include?(:html)
            format.text { render plain: body } if formats.include?(:text)
          end
        end
      end)
    end

    subject(:message) { TestMailer.test(user, formats).message }

    context "with html and text" do
      it "strips only the text part" do
        expect(message.text_part.decoded).to eq stripped
        expect(message.html_part.decoded).to eq text
      end
    end

    context "with only text" do
      let(:formats) { %i[text] }

      it "strips the body" do
        expect(message.decoded).to eq stripped
      end
    end

    context "with CRLF line breaks" do
      let(:formats) { %i[text] }
      let(:text) { "\r\n\r\n  föö  \r\n\r\n\r\n  bär  \r\n\r\n" }
      let(:stripped) { "  föö  \r\n\r\n\r\n  bär  \r\n" }

      it "strips the body" do
        expect(message.decoded).to eq stripped
      end
    end

    context "with only html" do
      let(:formats) { %i[html] }

      it "doesn't touch the body" do
        expect(message.decoded).to eq text
      end
    end

    context "with a locked user" do
      let(:user) { build_stubbed(:user, status: :locked) }

      it "has no parts" do
        expect(message.text_part).to be_nil
        expect(message.html_part).to be_nil
      end
    end
  end
end
