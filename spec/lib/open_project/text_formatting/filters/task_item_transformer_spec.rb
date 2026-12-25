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

RSpec.describe OpenProject::TextFormatting::Filters::TaskItemTransformer do
  def sanitize(html, plain_text: false)
    OpenProject::TextFormatting::Filters::SanitizationFilter.call(html, { plain_text: })
  end

  it "maps a Markdown task item" do
    doc = sanitize('<ul><li><input type="checkbox" checked="" disabled="" /> done <em>now</em></li></ul>')

    expect(doc.at_css("ul[data-task-list]")).to be_present
    expect(doc.at_css('li[data-task] > span[data-task="checked"]').inner_html).to eq("done <em>now</em>")
    expect(doc.at_css("input")).to be_nil
  end

  it "keeps a nested list after the item text" do
    doc = sanitize(<<~HTML.squish)
      <ul><li><input type="checkbox" disabled="" /> a<ul><li><input type="checkbox" disabled="" /> b</li></ul></li></ul>
    HTML

    expect(doc.at_css("li").element_children.map(&:name)).to eq(%w[span ul])
    expect(doc.css("span[data-task]").pluck("data-task")).to eq(%w[unchecked unchecked])
    expect(doc.css("span[data-task]").map(&:text)).to eq(%w[a b])
  end

  it "labels the first paragraph of a loose item" do
    doc = sanitize(%(<ul><li><input type="checkbox" disabled="" /> \n<p>first</p><p>second</p></li></ul>))

    expect(doc.at_css("li > p:first-of-type > span[data-task]").text).to eq("first")
    expect(doc.css("li > p").map(&:text)).to eq(%w[first second])
  end

  it "maps an editor to-do item before its nested list" do
    doc = sanitize(<<~HTML.squish)
      <table><tbody><tr class="op-uc-table--row"><td class="op-uc-table--cell"><ul class="todo-list op-uc-list_task-list op-uc-list"><li class="op-uc-list--item" data-list-item-id="e85680bb83510d21bcde20ed4ccd27b5d"><label class="todo-list__label"><input type="checkbox" disabled="disabled"><span class="todo-list__label__description op-uc-p">1 Nested todo list</span></label><ul class="todo-list op-uc-list_task-list op-uc-list"><li class="op-uc-list--item" data-list-item-id="effca5d56fb5bda7f7e5086954541c210"><label class="todo-list__label"><input type="checkbox" disabled="disabled"><span class="todo-list__label__description op-uc-p">1.1 Test</span></label></li><li class="op-uc-list--item" data-list-item-id="e5504c00dcf8ee58006dcd0246f9fb8b7"><label class="todo-list__label"><input type="checkbox" disabled="disabled"><span class="todo-list__label__description op-uc-p">1.2 Test</span></label></li></ul></li><li class="op-uc-list--item" data-list-item-id="eac31a4860d80b9ab6371a77b487144a2"><label class="todo-list__label"><input type="checkbox" disabled="disabled"><span class="todo-list__label__description op-uc-p">2</span></label></li><li class="op-uc-list--item" data-list-item-id="e8df29811f9136289017eb5cc5f6e79e3"><label class="todo-list__label"><input type="checkbox" disabled="disabled"><span class="todo-list__label__description op-uc-p">3</span></label></li></ul></td></tr></tbody></table>
    HTML

    outer = doc.at_css("td > ul > li")
    first = outer.element_children.first
    expect(first.name).to eq("span")
    expect(first["data-task"]).to eq("unchecked")
    expect(first.text).to eq("1 Nested todo list")
    expect(first.next_element.name).to eq("ul")
    expect(doc.css("span[data-task]").map(&:text)).to eq(["1 Nested todo list", "1.1 Test", "1.2 Test", "2", "3"])
    expect(doc.css("label, input")).to be_empty
  end

  it "recognizes an unclassed label inside a task list" do
    doc = sanitize(<<~HTML.squish)
      <ul class="op-uc-list_task-list"><li><label><input type="checkbox" checked="checked"><span>x</span></label></li></ul>
    HTML

    expect(doc.at_css('li[data-task] > span[data-task="checked"]').text).to eq("x")
  end

  it "keeps an editor checkbox when a later paragraph starts with a marker" do
    doc = sanitize(<<~HTML.squish)
      <ul class="todo-list"><li><label class="todo-list__label"><input type="checkbox" disabled="disabled"><span class="todo-list__label__description">Review invoice</span></label><p>[x] receipt attached</p></li></ul>
    HTML

    expect(doc.css("span[data-task]").map { [it["data-task"], it.text] }).to eq([["unchecked", "Review invoice"]])
    expect(doc.at_css("li > p").text).to eq("[x] receipt attached")
  end

  it "keeps an editor task's image in its label" do
    doc = sanitize(<<~HTML.squish)
      <ul class="todo-list"><li><label class="todo-list__label"><input type="checkbox" disabled="disabled"><span class="todo-list__label__description"><img src="/x.png" alt=""></span></label><p>Reference notes</p></li></ul>
    HTML

    expect(doc.at_css("li > span[data-task] > img")).to be_present
    expect(doc.at_css("li > p").text).to eq("Reference notes")
  end

  describe "an editor description with its own attributes" do
    let(:html) do
      '<ul class="todo-list"><li><label class="todo-list__label"><input type="checkbox" disabled="disabled">' \
        '<span class="todo-list__label__description" lang="de" title="T" aria-hidden="true">Freigabe</span></label></li></ul>'
    end

    it "keeps the attributes" do
      description = sanitize(html).at_css('li > span[data-task="unchecked"] > span')

      expect(description.to_h).to include("lang" => "de", "title" => "T")
      expect(description.text).to eq("Freigabe")
    end

    it "keeps the marker separated in plain-text output" do
      expect(sanitize(html, plain_text: true).text).to eq(" [ ] Freigabe")
    end
  end

  it "merges CKEditor's split labels" do
    doc = sanitize(<<~HTML.squish)
      <ul class="todo-list"><li><label class="todo-list__label"><input type="checkbox" disabled="disabled"><span class="todo-list__label__description">Foo </span></label><label class="todo-list__label todo-list__label_without-description"><a href="/x">Bar</a></label></li></ul>
    HTML

    span = doc.at_css("li > span[data-task]")
    expect(span.text).to eq("Foo Bar")
    expect(span.at_css("a").text).to eq("Bar")
  end

  it "finds an editor label wrapped in code" do
    doc = sanitize(<<~HTML.squish)
      <ul class="op-uc-list_task-list"><li><code><label class="op-uc-list__label"><input type="checkbox" disabled="disabled"><span class="op-uc-list__label__description">asdf</span></label></code></li></ul>
    HTML

    expect(doc.at_css('li[data-task] > span[data-task="unchecked"] > code').text).to eq("asdf")
    expect(doc.css("label, input")).to be_empty
  end

  it "finds an editor label wrapped in a link" do
    doc = sanitize(<<~HTML.squish)
      <ul class="op-uc-list_task-list"><li><a href="https://example.com/"><label class="op-uc-list__label"><input type="checkbox" checked="checked"><span class="op-uc-list__label__description">asdfasd</span></label><span> asdf</span></a></li></ul>
    HTML

    expect(doc.at_css('li[data-task] > span[data-task="checked"] > a').text).to eq("asdfasd asdf")
    expect(doc.css("label, input")).to be_empty
  end

  it "finds an editor checkbox wrapped in strong" do
    doc = sanitize(<<~HTML.squish)
      <ul class="op-uc-list_task-list"><li><label class="op-uc-list__label"><strong><input type="checkbox" disabled="disabled"></strong><span class="op-uc-list__label__description"><strong>asdf</strong></span></label></li></ul>
    HTML

    span = doc.at_css('li[data-task] > span[data-task="unchecked"]')
    expect(span.text).to eq("asdf")
    expect(span.at_css("strong", text: "asdf")).to be_present
    expect(doc.css("label, input")).to be_empty
  end

  it "ignores a checkbox inside a nested list when detecting the outer item" do
    doc = sanitize(<<~HTML.squish)
      <ul class="op-uc-list_task-list"><li>plain<ul><li><label><input type="checkbox" disabled="disabled"><span>inner</span></label></li></ul></li></ul>
    HTML

    expect(doc.at_css("li")["data-task"]).to be_nil
    expect(doc.at_css("li li > span[data-task]").text).to eq("inner")
  end

  it "keeps block content out of the label" do
    doc = sanitize(<<~HTML.squish)
      <ul class="todo-list"><li><label class="todo-list__label"><input type="checkbox" disabled="disabled"><span class="todo-list__label__description">text<div>block</div></span></label></li></ul>
    HTML

    span = doc.at_css("li > span[data-task]")
    expect(span.text).to eq("text")
    expect(span.next_element.name).to eq("div")
    expect(span.next_element.text).to eq("block")
  end

  it "keeps the text of elements the sanitizer unwraps in the label" do
    doc = sanitize(%(<ul><li><input type="checkbox" disabled="" /> foo <u>bar</u> baz</li></ul>))

    expect(doc.at_css("li > span[data-task]").text).to eq("foo bar baz")
  end

  it "keeps the text of unwrapped elements in an editor label" do
    doc = sanitize(<<~HTML.squish)
      <ul class="todo-list"><li><label class="todo-list__label"><input type="checkbox" disabled="disabled"><span class="todo-list__label__description">a <u>b</u> c</span></label></li></ul>
    HTML

    expect(doc.at_css("li > span[data-task]").text).to eq("a b c")
  end

  it "keeps phrasing content in the label" do
    doc = sanitize(%(<ul><li><input type="checkbox" disabled="" /> a <sub>b</sub><br><mark>c</mark></li></ul>))

    expect(doc.at_css("li > span[data-task]").inner_html).to eq("a <sub>b</sub><br><mark>c</mark>")
  end

  %w[details dl hr].each do |block|
    it "keeps a #{block} out of the label" do
      inner = block == "hr" ? "<hr>" : "<#{block}><ul><li>x</li></ul></#{block}>"
      doc = sanitize(%(<ul><li><input type="checkbox" disabled="" /> Parent#{inner}</li></ul>))

      span = doc.at_css("li > span[data-task]")
      expect(span.text).to eq("Parent")
      expect(span.next_element.name).to eq(block)
    end
  end

  it "maps an item holding only a macro" do
    doc = sanitize('<ul><li><input type="checkbox" disabled="" /> <macro class="toc"></macro></li></ul>')

    expect(doc.at_css('li > span[data-task="unchecked"] > macro')).to be_present
  end

  {
    "a nested list" => '<ul><li><input type="checkbox" disabled="" /> child</li></ul>',
    "a details element" => "<details><summary>s</summary>d</details>"
  }.each do |description, block|
    it "keeps the checkbox of a Markdown item starting with #{description}" do
      doc = sanitize(%(<ul><li><input type="checkbox" checked="" disabled="" />\n#{block}</li></ul>))

      expect(doc.at_css('li[data-task] > span[data-task="checked"]').text).to eq("")
      expect(doc.at_css("li").text).not_to include("[x]")
    end
  end

  it "maps an empty Markdown item" do
    doc = sanitize('<ul><li><input type="checkbox" checked="" disabled="" /> </li></ul>')

    expect(doc.at_css('ul[data-task-list] > li[data-task] > span[data-task="checked"]')).to be_present
    expect(doc.text).to be_blank
  end

  [
    ["a comment", "<!-- c -->"],
    ["a script", "<script>x</script>"],
    ["an empty element", "<em></em>"]
  ].each do |description, content|
    it "maps an item holding only #{description}" do
      doc = sanitize(%(<ul><li><input type="checkbox" disabled="" /> #{content}</li></ul>))

      expect(doc.at_css('li[data-task] > span[data-task="unchecked"]')).to be_present
      expect(doc.at_css("li").text).not_to include("[ ]")
    end
  end

  it "maps an empty editor to-do item" do
    doc = sanitize(<<~HTML.squish)
      <ul class="todo-list op-uc-list_task-list"><li><label class="todo-list__label"><input type="checkbox" disabled="disabled"><span class="todo-list__label__description"></span></label></li></ul>
    HTML

    expect(doc.at_css('ul[data-task-list] > li[data-task] > span[data-task="unchecked"]')).to be_present
    expect(doc.css("label, input")).to be_empty
  end

  describe "with a text marker" do
    {
      "a raw HTML item" => ["<ul><li>[x] done <em>now</em></li></ul>", "checked", "done <em>now</em>"],
      "an upper-case marker" => ["<ul><li>[X] upper</li></ul>", "checked", "upper"],
      "leading whitespace" => ["<ul><li>  [ ] open</li></ul>", "unchecked", "open"],
      "an ordered list" => ["<ol><li>[x] ordered</li></ol>", "checked", "ordered"],
      "a dash prefix" => ["<ul><li>- [x] Signed off</li></ul>", "checked", "Signed off"],
      "an asterisk prefix" => ["<ul><li>* [ ] star</li></ul>", "unchecked", "star"],
      "a number prefix" => ["<ul><li>1. [x] numbered</li></ul>", "checked", "numbered"],
      "a non-breaking space inside the brackets" => ["<ul><li>[&nbsp;] Review</li></ul>", "unchecked", "Review"]
    }.each do |description, (html, state, label)|
      it "maps #{description}" do
        doc = sanitize(html)

        expect(doc.at_css("[data-task-list] > li[data-task] > span[data-task='#{state}']").inner_html).to eq(label)
        expect(doc.at_css("li").text).not_to include("[")
      end
    end

    it "maps a marker in the first paragraph" do
      doc = sanitize("<ul><li>\n<p>[ ] para</p><p>more</p></li></ul>")

      expect(doc.at_css('li > p:first-of-type > span[data-task="unchecked"]').text).to eq("para")
    end

    it "prefers the leading marker over a later checkbox" do
      doc = sanitize('<ul><li>[ ] Check receipt <input type="checkbox" checked> evidence</li></ul>')

      expect(doc.css("span[data-task]").map { [it["data-task"], it.text] }).to eq([["unchecked", "Check receipt  evidence"]])
    end

    it "maps a marker followed only by whitespace" do
      doc = sanitize("<ul><li>[x]\n</li></ul>")

      expect(doc.at_css('li[data-task] > span[data-task="checked"]')).to be_present
    end

    {
      "without trailing whitespace" => "<ul><li>[x]</li></ul>",
      "inside an inline element" => "<ul><li><em>[x] em</em></li></ul>",
      "inside code" => "<ul><li><code>[x] code</code></li></ul>",
      "after other text" => "<ul><li>plain [x] mid</li></ul>"
    }.each do |description, html|
      it "leaves a marker #{description} as text" do
        doc = sanitize(html)

        expect(doc.at_css("li").text).to include("[x]")
        expect(doc.css("[data-task], [data-task-list]")).to be_empty
      end
    end

    it "leaves text markers alone in plain-text output" do
      doc = sanitize("<ul><li>[x] done</li></ul>", plain_text: true)

      expect(doc.at_css("li").text).to eq("[x] done")
    end
  end

  it "writes markers as text for plain-text output" do
    doc = sanitize(<<~HTML.squish, plain_text: true)
      <ul><li><input type="checkbox" checked="" disabled="" /> done</li><li><input type="checkbox" disabled="" /> open</li></ul>
    HTML

    expect(doc.css("li").map(&:text)).to eq(["[x] done", "[ ] open"])
    expect(doc.css("[data-task], [data-task-list]")).to be_empty
  end

  it "separates editor items in plain-text output" do
    doc = sanitize(<<~HTML.squish, plain_text: true)
      <table><tbody><tr><td><ul class="todo-list"><li><label class="todo-list__label"><input type="checkbox" checked="checked" disabled="disabled"><span class="todo-list__label__description">p1</span></label><ul class="todo-list"><li><label class="todo-list__label"><input type="checkbox" disabled="disabled"><span class="todo-list__label__description">p2</span></label></li></ul></li></ul></td></tr></tbody></table>
    HTML

    expect(doc.text).to match(/\[x\] p1\s+\[ \] p2/)
  end

  it "separates an empty editor item in plain-text output" do
    doc = sanitize(<<~HTML.squish, plain_text: true)
      <table><tbody><tr><td><ul class="todo-list"><li><label class="todo-list__label"><input type="checkbox" disabled="disabled"><span class="todo-list__label__description">done</span></label></li><li><label class="todo-list__label"><input type="checkbox" checked="checked" disabled="disabled"><span class="todo-list__label__description"></span></label></li></ul></td></tr></tbody></table>
    HTML

    expect(doc.text).to eq(" [ ] done [x]")
  end

  it "labels an image-only item by its alt text" do
    doc = sanitize('<ul><li><input type="checkbox" disabled="" /> <img src="/x.png" alt="shot"></li></ul>')

    expect(doc.at_css('li[data-task] > span[data-task="unchecked"] > img')).to be_present
    expect(doc.at_css("input")).to be_nil
  end

  [["an empty alt", ' alt=""'], ["no alt", ""]].each do |description, alt|
    it "maps an image-only item with #{description}" do
      doc = sanitize(%(<ul><li><input type="checkbox" disabled="" /> <img src="/x.png"#{alt}></li></ul>))

      expect(doc.at_css('li[data-task] > span[data-task="unchecked"] > img')).to be_present
      expect(doc.at_css("li").text).not_to include("[ ]")
    end
  end

  it "writes a bare marker for an empty item in plain-text output" do
    doc = sanitize('<ul><li><input type="checkbox" checked="" disabled="" /> </li></ul>', plain_text: true)

    expect(doc.at_css("li").text).to eq("[x]")
    expect(doc.css("[data-task], [data-task-list]")).to be_empty
  end

  it "strips hand-written task attributes" do
    doc = sanitize(<<~HTML.squish)
      <ul data-task-list><li data-task="checked&quot; onclick=&quot;x">t</li><li><span data-task="checked">s</span></li></ul>
    HTML

    expect(doc.css("[data-task], [data-task-list]")).to be_empty
    expect(doc.css("li").map(&:text)).to eq(%w[t s])
  end

  it "ignores an orphan task item" do
    doc = sanitize('<li><input type="checkbox" disabled="" /> orphan</li>')

    expect(doc.text).to include("orphan")
    expect(doc.css("[data-task-list]")).to be_empty
  end
end
