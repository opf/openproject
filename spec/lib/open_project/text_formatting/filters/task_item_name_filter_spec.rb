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

RSpec.describe OpenProject::TextFormatting::Filters::TaskItemNameFilter do
  subject(:doc) { described_class.call(html) }

  def states = doc.css("span[data-task]").pluck("data-task")

  context "with item text" do
    let(:html) { '<ul><li><span data-task="checked">done</span></li></ul>' }

    it "keeps the state" do
      expect(states).to eq(%w[checked])
    end
  end

  context "with an image that has alt text" do
    let(:html) { '<ul><li><span data-task="unchecked"><img src="/x.png" alt="Diagram"></span></li></ul>' }

    it "keeps the state" do
      expect(states).to eq(%w[unchecked])
    end
  end

  context "with content rendered in the browser" do
    let(:html) do
      '<ul><li><span data-task="checked">See <opce-macro-wp-quickinfo data-id="1"></opce-macro-wp-quickinfo></span></li>' \
        '<li><span data-task="unchecked"><macro class="embedded-table"></macro></span></li></ul>'
    end

    it "moves it out of the label" do
      expect(doc.css("li").map { it.element_children.map(&:name) })
        .to eq([%w[span opce-macro-wp-quickinfo], %w[span macro]])
      expect(states).to eq(%w[checked unchecked-unnamed])
    end
  end

  context "with block content added after sanitizing" do
    let(:html) do
      '<ul><li><span data-task="checked">done<nav><a href="#a">A</a></nav> tail</span></li>' \
        '<li><span data-task="unchecked"><nav><a href="#b">B</a></nav></span></li></ul>'
    end

    it "moves the block and what follows it out of the label" do
      items = doc.css("li")
      expect(items.map { it.element_children.map(&:name) }).to eq([%w[span nav], %w[span nav]])
      expect(items.first.text).to eq("doneA tail")
      expect(states).to eq(%w[checked unchecked-unnamed])
    end
  end

  context "with a block inside an inline wrapper" do
    let(:html) { '<ul><li><span data-task="unchecked"><strong><nav><a href="#a">A</a></nav></strong></span></li></ul>' }

    it "moves the wrapper out of the label" do
      expect(doc.at_css("li").element_children.map(&:name)).to eq(%w[span strong])
      expect(states).to eq(%w[unchecked-unnamed])
    end
  end

  context "with text before a block in an inline wrapper" do
    let(:html) do
      '<ul><li><span data-task="checked">' \
        '<strong>Publish <em>notes</em><nav><a href="#a">A</a></nav> now</strong>' \
        "</span></li></ul>"
    end

    it "splits the wrapper at the block" do
      span = doc.at_css("span[data-task]")
      expect(span.inner_html).to eq("<strong>Publish <em>notes</em></strong>")
      expect(span.next_sibling.to_html).to eq('<strong><nav><a href="#a">A</a></nav> now</strong>')
      expect(states).to eq(%w[checked])
    end
  end

  context "with an image labeled by aria-label" do
    let(:html) { '<ul><li><span data-task="unchecked"><img src="/x.png" alt="" aria-label="Diagram"></span></li></ul>' }

    it "keeps the state" do
      expect(states).to eq(%w[unchecked])
    end
  end

  context "with only a non-breaking space" do
    let(:html) { '<ul><li><span data-task="unchecked">&nbsp;</span></li></ul>' }

    it "marks the item as unnamed" do
      expect(states).to eq(%w[unchecked-unnamed])
    end
  end

  context "with only text hidden from assistive technology" do
    let(:html) { '<ul><li><span data-task="checked"><span aria-hidden="true">✓</span></span></li></ul>' }

    it "marks the item as unnamed" do
      expect(states).to eq(%w[checked-unnamed])
    end
  end

  context "with hidden and exposed text" do
    let(:html) { '<ul><li><span data-task="checked"><span aria-hidden="true">✓</span> done</span></li></ul>' }

    it "keeps the state" do
      expect(states).to eq(%w[checked])
    end
  end

  context "without visible text" do
    let(:html) do
      '<ul><li><span data-task="checked"><img src="/x.png" alt=""></span></li>' \
        '<li><span data-task="unchecked"><em></em></span></li></ul>'
    end

    it "marks the items as unnamed" do
      expect(states).to eq(%w[checked-unnamed unchecked-unnamed])
    end
  end
end
