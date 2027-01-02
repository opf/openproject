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

RSpec.describe AI::SubjectSuggestions::PlainSubject do
  it "turns a model answer into a plain single line subject" do
    {
      "  Fix login\non Safari\n\nThe subject names the browser." => "Fix login on Safari",
      "# **Fix** _login_ on `Safari`" => "Fix login on Safari",
      "```\nFix login on Safari\n```" => "Fix login on Safari",
      "[Fix login](https://example.com) on <b>Safari</b>" => "Fix login on Safari",
      "„Anmeldung in Safari reparieren“" => "Anmeldung in Safari reparieren",
      "'«Fix login»'" => "Fix login",
      "Fix \"Sign in\" button" => "Fix \"Sign in\" button",
      "Fix &amp; deploy" => "Fix & deploy",
      "\n\n" => ""
    }.each do |answer, subject|
      expect(described_class.call(answer)).to eq(subject), "for #{answer.inspect}"
    end
  end

  it "cuts a long answer to the subject length, at a word boundary where there is one" do
    expect(described_class.call("#{'word ' * 60}end")).to eq(("word " * 51).strip)
    expect(described_class.call("x" * 300)).to eq("x" * 255)
  end
end
