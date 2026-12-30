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

module FormFields
  module Primerized
    class BlockNoteEditorInput
      include Capybara::DSL
      include WaitHelpers

      # Since blocknote-extensions 0.3.1 the work package search is portalled into
      # BlockNote's `.bn-container`, a sibling of the contenteditable - so it is no longer
      # part of `element`.
      SEARCH_POPOVER = ".op-bn-search"

      def open_command_dialog
        send_keys_to_editor("/")
      end

      def open_add_image_dialog
        send_keys_to_editor("/image")
        send_keys(:enter)
      end

      def open_add_work_package_dialog
        send_keys_to_editor("/work package")
        send_keys(:enter)
      end

      def open_create_work_package_dialog
        choose_slash_menu_item("create", "Create new work package")
      end

      def open_insert_attribute_dialog
        choose_slash_menu_item("attribute", "Work package attribute")
      end

      def open_insert_project_attribute_dialog
        choose_slash_menu_item("project attribute", "Project attribute")
      end

      # The slash menu filters asynchronously, so an early Enter would still pick its first item.
      # It also leaves out entries whose permission the editor is still checking right after
      # loading, and keeps them out for a query typed in the meantime, so it is typed again.
      def choose_slash_menu_item(query, title)
        typed = "/#{query}"
        page.document.synchronize do
          send_keys_to_editor(typed)
          shadow_root.find("[role='option']", text: title, wait: 1).click
        rescue Capybara::ElementNotFound
          element.send_keys(*Array.new(typed.length, :backspace))
          raise
        end
      end

      def insert_block_equation(latex)
        insert_equation("/block equation", latex)
      end

      def insert_inline_equation(latex)
        insert_equation("/inline equation", latex)
      end

      def insert_diagram(appended_source = nil)
        send_keys_to_editor("/diagram")
        send_keys(:enter)
        return if appended_source.nil?

        send_keys(:enter)
        shadow_root.find(".bn-preview-with-source-popup[data-open='true']")
        send_keys(appended_source)
      end

      def insert_code_block(code, language:)
        send_keys_to_editor("/code block")
        send_keys(:enter)
        send_keys(code)
        code_block = shadow_root.find("[data-content-type='codeBlock']")
        code_block.hover
        code_block.find("select").find("option", exact_text: language).select_option
      end

      def click_formatting_toolbar_button(label)
        shadow_root.find("button[aria-label='#{label}']").click
      end

      def insert_table
        send_keys_to_editor("/table")
        send_keys(:enter)
      end

      def open_table_row_menu
        shadow_root.first("table td, table th").hover
        shadow_root.find(".bn-table-handle:not([style*='rotate'])").click
      end

      def open_table_cell_menu(cell)
        handle = page.document.synchronize do
          cell.hover
          shadow_root.find(".bn-table-cell-handle", wait: 0).tap do |current|
            raise Capybara::ExpectationNotMet, "Cell handle is not on the hovered cell" unless horizontally_within?(current, cell)
          end
        end
        handle.click
      end

      # The colors menu lists the text colors first, then the background colors, with the same names.
      def pick_table_cell_color(name, background: false)
        click_table_menu_item("Colors", hover: true)
        shadow_root.all("[role='menuitem']", text: /#{name}\z/, minimum: 2)[background ? 1 : 0].click
        send_keys(:escape)
      end

      def click_table_menu_item(text, hover: false)
        item = shadow_root.find(".bn-menu-item", exact_text: text)
        hover ? item.hover : item.click
      end

      def create_work_package_form
        page.find("[data-testid='create-wp-modal']")
      end

      # Portalled out of the editor like the create form, so it is in the light DOM.
      def insert_attribute_dialog
        page.find("[role='dialog'][aria-label='Insert work package attribute']")
      end

      def insert_project_attribute_dialog
        page.find("[role='dialog'][aria-label='Insert project attribute']")
      end

      def fill_in(content)
        send_keys_to_editor(content)
      end

      def attach_file(path)
        # find_field queries by XPath, which WebDriver does not support inside shadow roots
        input = shadow_root.find("input[type='file']", visible: :all) # rubocop:disable Capybara/SpecificFinders
        input.attach_file(path, make_visible: true)
      end

      def search_work_package(text)
        page.execute_script(fill_in_work_package_search_input(text))
      end

      def search_and_select_work_package(search_term, subject)
        # These two actions have to be done together in one execution,
        # because otherwise the onBlur of the search input triggers and
        # removes the whole search input from the DOM
        page.evaluate_async_script(<<~JS)
          #{fill_in_work_package_search_input(search_term)}
          #{select_from_work_package_dropdown(subject)}
        JS
      end

      # The subjects the search dropdown currently offers, in the order it lists them.
      def search_results
        page.evaluate_script(<<~JS)
          Array.prototype.slice
            .call(#{shadow_root_query}.querySelectorAll("#{SEARCH_POPOVER} [role='option'] .op-bn-work-package--title"))
            .map(function(title) { return title.textContent.trim(); });
        JS
      end

      def search_popover_open?
        page.evaluate_script(%(!!#{shadow_root_query}.querySelector("#{SEARCH_POPOVER}")))
      end

      # Unfortunately, blocknote-extensions search input is removed
      # on every blur event, and checking for elements to be on the
      # screen with capybara triggers those. Therefore it's done via js.
      def wait_for_shadow_content(text)
        page.evaluate_async_script(<<~JS)
          (function(done) {
            var shadowRoot = #{shadow_root_query};
            var textToFind = #{text.to_json};
            #{shadow_root_observe_js}

            shadowRootWaitFor(shadowRoot, function() {
              return shadowRoot.textContent.includes(textToFind);
            }, done);
          })(arguments[arguments.length - 1]);
        JS
      end

      def content
        # capybara does not yet support getting content directly
        # on shadow roots
        page.evaluate_script(<<~JS)
          document.querySelector('op-block-note')?.shadowRoot?.innerHTML ?? '';
        JS
      end

      def shadow_root
        page.document.synchronize do
          page.find("op-block-note").shadow_root or raise Capybara::ElementNotFound, "op-block-note has no shadow root yet"
        end
      end

      # Simulates pasting one or more links into the editor — a common user
      # interaction (e.g. copying a link from an email or browser and pasting it).
      #
      # Uses a synthetic ClipboardEvent because the Ctrl+K link insertion requires
      # the formatting toolbar to be visible (text must be selected first), which
      # has no reliable programmatic equivalent in Capybara/Selenium. The synthetic
      # event exercises the same ProseMirror paste handler code path as a real Ctrl+V.
      #
      # @example Single link
      #   editor.paste_links(text: "Example", url: "https://example.com")
      #
      # @example Multiple links
      #   editor.paste_links(
      #     { text: "One", url: "https://one.com" },
      #     { text: "Two", url: "https://two.com" }
      #   )
      def paste_links(*links)
        el = element
        el.click

        html = links.map { |l| %(<a href="#{l[:url]}">#{l[:text]}</a>) }.join(" ")
        plain = links.pluck(:text).join(" ")

        page.execute_script(<<~JS, el.native, html, plain)
          const el = arguments[0];
          const dt = new DataTransfer();
          dt.setData('text/html', arguments[1]);
          dt.setData('text/plain', arguments[2]);
          el.dispatchEvent(new ClipboardEvent('paste', { clipboardData: dt, bubbles: true, cancelable: true }));
        JS
      end

      def element
        shadow_root.find("div[role='textbox']")
      end

      # Retries the given block using Capybara's default wait time until it returns
      # truthy. Use this before checking a database field that is written by the
      # editor's async autosave.
      def wait_for_autosave(&)
        page.document.synchronize(Capybara.default_max_wait_time) do
          raise Capybara::ElementNotFound unless yield
        end
      end

      # Triggers undo in the editor by dispatching a synthetic Ctrl-Z keydown event
      # directly to the shadow-DOM contenteditable element. Selenium's send_keys does
      # not reliably deliver modifier-key chords to elements inside a shadow DOM, so
      # we use execute_script instead. ProseMirror processes all keydown events on
      # its editor div regardless of isTrusted.
      def undo
        page.execute_script(<<~JS)
          var shadowRoot = #{shadow_root_query};
          var element = shadowRoot.querySelector('div[role="textbox"]');
          element.focus();
          element.dispatchEvent(new KeyboardEvent('keydown', {
            key: 'z',
            code: 'KeyZ',
            ctrlKey: true,
            bubbles: true,
            cancelable: true,
            composed: true
          }));
        JS
      end

      # Without KaTeX's stylesheet the MathML copy of each formula shows next to the HTML one.
      def katex_stylesheet_applied?
        page.evaluate_script(<<~JS)
          getComputedStyle(#{shadow_root_query}.querySelector('.katex-mathml')).position === 'absolute'
        JS
      end

      def code_block_language_picker_background
        page.evaluate_script(<<~JS)
          getComputedStyle(#{shadow_root_query}.querySelector('[data-content-type="codeBlock"] select')).background
        JS
      end

      def heading_to_paragraph_font_size_ratio
        heading_font_size, paragraph_font_size = page.evaluate_script(<<~JS)
          [
            getComputedStyle(#{shadow_root_query}.querySelector('[data-content-type="heading"]')).fontSize,
            getComputedStyle(#{shadow_root_query}.querySelector('[data-content-type="paragraph"]')).fontSize,
          ]
        JS
        heading_font_size.to_f / paragraph_font_size.to_i
      end

      def heading_block_id(text)
        page.evaluate_script(<<~JS, text)
          Array.from(#{shadow_root_query}.querySelectorAll('[data-content-type="heading"]'))
            .find((heading) => heading.textContent.trim() === arguments[0])
            .parentElement.dataset.id
        JS
      end

      # IntersectionObserver also accounts for the scrolling panel clipping the heading.
      def heading_in_viewport?(block_id)
        page.evaluate_async_script(<<~JS, block_id)
          const [blockId, done] = arguments;
          const heading = #{shadow_root_query}.querySelector(`[data-id="${blockId}"] > [data-content-type="heading"]`);
          if (!heading) return done(null);

          new IntersectionObserver((entries, observer) => {
            observer.disconnect();
            done(entries[0].intersectionRatio > 0.99);
          }).observe(heading);
        JS
      end

      private

      def horizontally_within?(element, container)
        x, _, width, = bounding_rect(element)
        left, _, container_width, = bounding_rect(container)
        (x + (width / 2)).between?(left, left + container_width)
      end

      def send_keys_to_editor(keys)
        element.send_keys(keys)
      end

      def insert_equation(slash_command, latex)
        send_keys_to_editor(slash_command)
        send_keys(:enter)
        send_keys(latex)
      end

      def shadow_root_observe_js
        <<~JS
          function shadowRootWaitFor(shadowRoot, tryFunction, done) {
            if (tryFunction()) {
              if (done) done();
              return;
            }
            var observer = new MutationObserver(function() {
              if (tryFunction()) {
                observer.disconnect();
                if (done) done();
              }
            });
            observer.observe(shadowRoot, { childList: true, subtree: true });
          }
        JS
      end

      # Unfortunately, the search input is removed on every blur event (starting with blocknote-extensions 0.0.24).
      # Capybara triggers those and therefore leads to always red tests.
      # The input needs to be operated completely by javascript to avoid any blurring.
      def fill_in_work_package_search_input(text)
        <<~JS
          (function() {
            var value = #{text.to_json};
            var shadowRoot = #{shadow_root_query};
            #{shadow_root_observe_js}

            // One does not simply call `.value=` on a react input element
            shadowRootWaitFor(shadowRoot, function() {
              var input = shadowRoot.querySelector("input[placeholder='Search by work package ID or subject']");
              if (!input) return false;
              var prototype = Object.getPrototypeOf(input);
              var prototypeValueSetter = Object.getOwnPropertyDescriptor(prototype, 'value').set;
              prototypeValueSetter.call(input, value);
              input.dispatchEvent(new Event('input', { bubbles: true }));
              input.dispatchEvent(new Event('change', { bubbles: true }));
              return true;
            });
          })();
        JS
      end

      # Unfortunately, the search input is removed on every blur event (starting with blocknote-extensions 0.0.24).
      # Capybara triggers those and therefore leads to always red tests.
      # The input needs to be operated completely by javascript to avoid any blurring.
      def select_from_work_package_dropdown(text)
        <<~JS
          (function(done) {
            var shadowRoot = #{shadow_root_query};
            var textToClick = #{text.to_json}.trim();
            #{shadow_root_observe_js}

            shadowRootWaitFor(shadowRoot, function() {
              var titles = Array.prototype.slice
                .call(shadowRoot.querySelectorAll("#{SEARCH_POPOVER} .op-bn-work-package--title"));
              var span = titles.find(function(s) { return s.textContent.trim() === textToClick; });
              var element = span && span.closest("[role='option']");
              if (element) {
                // Since blocknote-extensions 0.3.1 an option activates on click;
                // its mousedown only keeps the focus in the search input.
                element.dispatchEvent(new MouseEvent("mousedown", { bubbles: true }));
                element.dispatchEvent(new MouseEvent("click", { bubbles: true }));
                return true;
              }
              return false;
            }, done);
          })(arguments[arguments.length - 1]);
        JS
      end

      def shadow_root_query
        "document.querySelector('op-block-note').shadowRoot"
      end
    end
  end
end
