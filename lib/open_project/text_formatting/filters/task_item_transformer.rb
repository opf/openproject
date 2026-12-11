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

module OpenProject::TextFormatting
  module Filters
    class TaskItemTransformer
      EDITOR_LIST_CLASS = "op-uc-list_task-list"
      EDITOR_LABEL_CLASS = "todo-list__label"
      HIDDEN_ELEMENTS = %w[script style svg].freeze
      LIST_ELEMENTS = %w[ul ol].freeze
      PHRASING_ELEMENTS = %w[
        a abbr b bdo br cite code del dfn em i img ins kbd mark q ruby rp rt s samp small span strike strong
        sub sup time tt var wbr
      ].freeze
      INLINE_MACROS = %w[mention opce-macro-wp-quickinfo].freeze
      LABEL_BOUNDARIES = (SanitizationFilter::BASE_ALLOWLIST[:elements] - PHRASING_ELEMENTS).to_set.freeze
      TEXT_MARKER = /\A[[:space:]]*(?:[-+*]|\d+\.)?[[:space:]]*\[([xX[:space:]])\](?=[[:space:]])/

      def self.visible_text?(node)
        return node.content.present? if node.text?
        return false unless exposed_element?(node)
        return true if labeled?(node) || client_rendered?(node)

        node.children.any? { visible_text?(it) }
      end

      def self.labeled?(node)
        case node.name
        when "img" then [node["alt"], node["aria-label"]].any?(&:present?)
        when "a" then node.key?("href") && node["aria-label"].present?
        else false
        end
      end

      def self.phrasing?(node)
        !node.element? || PHRASING_ELEMENTS.include?(node.name) || INLINE_MACROS.include?(node.name)
      end

      def self.exposed_element?(node)
        node.element? && HIDDEN_ELEMENTS.exclude?(node.name) && node["aria-hidden"] != "true"
      end

      def self.client_rendered?(node)
        node.name == "macro" || node.name.start_with?("opce-")
      end
      private_class_method :labeled?, :exposed_element?, :client_rendered?

      def initialize(plain_text: false)
        @plain_text = plain_text
        @generated = Set.new.compare_by_identity
        @editor_lists = Set.new.compare_by_identity
      end

      def call(env)
        node = env[:node]
        return unless node.element?

        @editor_lists << node if class?(node, EDITOR_LIST_CLASS)
        strip_task_attributes(node)
        return unless node.name == "li"

        if (checkbox = markdown_checkbox(node))
          build_task(node, checkbox, separate: false, blank_as_text: true)
        elsif (checkbox = editor_checkbox(node))
          build_task(node, checkbox, separate: true)
        elsif (checkbox = text_marker_checkbox(node))
          build_task(node, checkbox, separate: false)
        end
      end

      private

      def strip_task_attributes(node)
        return if @generated.include?(node)

        node.remove_attribute("data-task")
        node.remove_attribute("data-task-list")
      end

      def markdown_checkbox(item)
        first = item.children.find { !blank_text?(it) }
        first if checkbox?(first)
      end

      def text_marker_checkbox(item)
        return if @plain_text

        container = item.at_xpath("./p[1]") || item
        text = container.children.first
        match = TEXT_MARKER.match(text.content) if text&.text?
        return unless match

        text.content = match.post_match
        checkbox = item.document.create_element("input", type: "checkbox")
        checkbox["checked"] = "" if match[1].casecmp?("x")
        text.add_previous_sibling(checkbox)
      end

      def editor_checkbox(item)
        return unless item.at_xpath(".//input")

        labels = own_elements(item).select { it.name == "label" && editor_label?(it, item) }
        checkbox = labels.lazy.filter_map { |label| own_elements(label).find { checkbox?(it) } }.first
        return unless checkbox

        unwrap_editor_markup(item, labels, checkbox)
        checkbox
      end

      def own_elements(node)
        node.element_children.flat_map do |child|
          LIST_ELEMENTS.include?(child.name) ? [] : [child, *own_elements(child)]
        end
      end

      def editor_label?(label, item)
        class?(label, EDITOR_LABEL_CLASS) || item.ancestors.any? { @editor_lists.include?(it) }
      end

      def class?(node, name)
        node["class"]&.include?(name) && node.classes.include?(name)
      end

      def unwrap_editor_markup(item, labels, checkbox)
        description = checkbox.next_element
        labels.each { unwrap(it) }
        unwrap(description) if description&.name == "span" && (@plain_text || description.keys.without("class").empty?)
        item.prepend_child(checkbox.unlink)
      end

      def unwrap(node)
        node.replace(node.children)
      end

      def checkbox?(node)
        node&.name == "input" && node["type"]&.downcase == "checkbox"
      end

      def build_task(item, checkbox, separate:, blank_as_text: false)
        content = task_content(checkbox)
        checked = checkbox.key?("checked")
        as_text = @plain_text || (blank_as_text && item.children.all? { it.equal?(checkbox) || blank_text?(it) })

        if !as_text
          wrap_in_label_span(item, checkbox, strip_leading_whitespace(content), checked)
        elsif content.any? { visible_text?(it) }
          write_text_marker(strip_leading_whitespace(content), checked, separate:)
        else
          write_bare_marker(checkbox, content, checked, separate:)
        end
        checkbox.unlink
      end

      def write_bare_marker(checkbox, content, checked, separate:)
        content.each { it.unlink if blank_text?(it) }
        prefix = separate ? " " : ""
        checkbox.add_previous_sibling(text_node("#{prefix}#{marker(checked)}", checkbox))
      end

      def write_text_marker(content, checked, separate:)
        prefix = separate ? " " : ""
        content.first.add_previous_sibling(text_node("#{prefix}#{marker(checked)} ", content.first))
      end

      def marker(checked)
        checked ? "[x]" : "[ ]"
      end

      def task_content(checkbox)
        run = inline_siblings(checkbox)
        following = (run.last || checkbox).next_sibling
        return run unless following&.name == "p" && run.all? { blank_text?(it) || it.comment? }

        following.children.to_a
      end

      def inline_siblings(checkbox)
        nodes = []
        node = checkbox.next_sibling
        while node && !label_boundary?(node)
          nodes << node
          node = node.next_sibling
        end
        nodes
      end

      def strip_leading_whitespace(nodes)
        while nodes.first && (blank_text?(nodes.first) || nodes.first.comment?)
          nodes.shift.unlink
        end
        nodes.first.content = nodes.first.content.lstrip if nodes.first&.text?
        nodes
      end

      def wrap_in_label_span(item, checkbox, content, checked)
        span = item.document.create_element("span", "data-task" => checked ? "checked" : "unchecked")
        (content.first || checkbox).add_previous_sibling(span)
        content.each { span.add_child(it) }

        item["data-task"] = ""
        @generated << item << span
        mark_list(item.parent)
      end

      def mark_list(list)
        return unless list && LIST_ELEMENTS.include?(list.name)

        list["data-task-list"] = ""
        @generated << list
      end

      def label_boundary?(node)
        node.element? && LABEL_BOUNDARIES.include?(node.name)
      end

      def visible_text?(node)
        self.class.visible_text?(node)
      end

      def blank_text?(node)
        node.text? && node.content.strip.empty?
      end

      def text_node(content, near)
        Nokogiri::XML::Text.new(content, near.document)
      end
    end
  end
end
