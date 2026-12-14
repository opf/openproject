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
require_relative "expected_markdown"

RSpec.describe OpenProject::TextFormatting,
               "lists" do
  include_context "expected markdown modules"

  context "ordered lists" do
    it_behaves_like "format_text produces" do
      let(:raw) do
        <<~RAW
          1. First item
          2. Second item
          3. Third item
          5. Item out of line
        RAW
      end

      let(:expected) do
        <<~EXPECTED
          <ol class="op-uc-list">
            <li class="op-uc-list--item">First item</li>
            <li class="op-uc-list--item">Second item</li>
            <li class="op-uc-list--item">Third item</li>
            <li class="op-uc-list--item">Item out of line</li>
          </ol>
        EXPECTED
      end
    end
  end

  context "unordered lists" do
    it_behaves_like "format_text produces" do
      let(:raw) do
        <<~RAW
          * First item
          * Second item
            * First subitem of second item
          * Third item
        RAW
      end

      let(:expected) do
        <<~EXPECTED
          <ul class="op-uc-list">
            <li class="op-uc-list--item">First item</li>
            <li class="op-uc-list--item">Second item
            <ul class="op-uc-list">
              <li class="op-uc-list--item">First subitem of second item</li>
            </ul>
            </li>
            <li class="op-uc-list--item">Third item</li>
          </ul>
        EXPECTED
      end
    end
  end

  context "todo list" do
    it_behaves_like "format_text produces" do
      let(:raw) do
        <<~RAW
          *   [ ] First ToDo
          *   [ ] Second ToDo
          *   [ ] Third ToDo
        RAW
      end

      let(:expected) do
        <<~EXPECTED
          <ul class="op-uc-list_task-list op-uc-list">
            <li class="op-uc-list--item_task op-uc-list--item"><label><input type="checkbox" class="op-uc-list--task-checkbox" disabled> First ToDo</label></li>
            <li class="op-uc-list--item_task op-uc-list--item"><label><input type="checkbox" class="op-uc-list--task-checkbox" disabled> Second ToDo</label></li>
            <li class="op-uc-list--item_task op-uc-list--item"><label><input type="checkbox" class="op-uc-list--task-checkbox" disabled> Third ToDo</label></li>
          </ul>
        EXPECTED
      end
    end

    context "with an item that has no text" do
      it_behaves_like "format_text produces" do
        let(:raw) do
          <<~RAW
            *   [ ]
            *   [x]
            *   [ ] Third ToDo
          RAW
        end

        let(:expected) do
          <<~EXPECTED
            <ul class="op-uc-list_task-list op-uc-list">
              <li class="op-uc-list--item_task op-uc-list--item"><label><input type="checkbox" class="op-uc-list--task-checkbox" disabled aria-label="Incomplete task"> </label></li>
              <li class="op-uc-list--item_task op-uc-list--item"><label><input type="checkbox" class="op-uc-list--task-checkbox" disabled checked aria-label="Completed task"> </label></li>
              <li class="op-uc-list--item_task op-uc-list--item"><label><input type="checkbox" class="op-uc-list--task-checkbox" disabled> Third ToDo</label></li>
            </ul>
          EXPECTED
        end
      end
    end

    context "with the text starting on the next line" do
      it_behaves_like "format_text produces" do
        let(:raw) do
          "*   [ ]  \n    Second line\n"
        end

        let(:expected) do
          <<~EXPECTED
            <ul class="op-uc-list_task-list op-uc-list">
              <li class="op-uc-list--item_task op-uc-list--item"><label><input type="checkbox" class="op-uc-list--task-checkbox" disabled> <br>
              Second line</label></li>
            </ul>
          EXPECTED
        end
      end
    end

    context "with the text starting in the next paragraph" do
      it_behaves_like "format_text produces" do
        let(:raw) do
          <<~RAW
            *   [ ]

                First paragraph
          RAW
        end

        let(:expected) do
          <<~EXPECTED
            <ul class="op-uc-list_task-list op-uc-list">
              <li class="op-uc-list--item_task op-uc-list--item">
                <p class="op-uc-p"><label><input type="checkbox" class="op-uc-list--task-checkbox" disabled> First paragraph</label></p>
              </li>
            </ul>
          EXPECTED
        end
      end
    end

    context "with a box in a code block" do
      it_behaves_like "format_text produces" do
        let(:raw) do
          <<~RAW
            ```
            *   [ ]
            ```
          RAW
        end

        let(:expected) do
          <<~EXPECTED
            <pre class="op-uc-code-block">*   [ ]
            </pre>
          EXPECTED
        end
      end
    end

    context "in a table" do
      it_behaves_like "format_text produces" do
        let(:raw) do
          <<~RAW
            <table>
              <tbody>
                <tr>
                  <td>
                    <ul class="op-uc-list_task-list op-uc-list">
                      <li>
                        <code class='op-uc-code'>
                          <label class="op-uc-list__label"><input type="checkbox" disabled="disabled">
                            <span class="op-uc-list__label__description">asdf</span>
                          </label>
                        </code>
                      </li>
                    </ul>
                  </td>
                  <td>
                    <ul class="op-uc-list_task-list op-uc-list">
                      <li>
                        <a class="op-uc-link" target="_top" href="https://example.com/">
                          <label class="op-uc-list__label">
                            <input type="checkbox" disabled="disabled">
                            <span class="op-uc-list__label__description">asdfasd</span>
                          </label>
                          <span class="op-uc-list__label__description"> asdf</span>
                        </a>
                      </li>
                    </ul>
                  </td>
                  <td>
                    <ul class="op-uc-list_task-list op-uc-list">
                      <li>
                        <label class="op-uc-list__label">
                          <input type="checkbox" disabled="disabled">
                          <span
                            class="op-uc-list__label__description">asdfasdf</span>
                          </label>
                        </li>
                    </ul>
                  </td>
                </tr>
                <tr>
                  <td>
                    <ul class="op-uc-list_task-list op-uc-list">
                      <li>
                        <label class="op-uc-list__label">
                          <input type="checkbox" disabled="disabled">
                        </label>
                      </li>
                    </ul>
                  </td>
                  <td>
                    <ul class="op-uc-list_task-list op-uc-list">
                      <li>
                        <label class="op-uc-list__label">
                          <strong>
                            <input type="checkbox" disabled="disabled">
                          </strong>
                          <span
                            class="op-uc-list__label__description">
                            <strong>asdf</strong>
                          </span>
                        </label>
                      </li>
                    </ul>
                  </td>
                  <td>
                    <ul class="op-uc-list_task-list op-uc-list">
                      <li>
                        <label class="op-uc-list__label">
                          <input type="checkbox" disabled="disabled"></label>
                        </li>
                    </ul>
                  </td>
                </tr>
              </tbody>
            </table>
          RAW
        end

        let(:expected) do
          <<~EXPECTED
            <figure class="op-uc-figure">#{' '}
              <div class="op-uc-figure--content">
                <table class="op-uc-table">
                  <tbody>
                    <tr class="op-uc-table--row">
                      <td class="op-uc-table--cell">
                        <ul class="op-uc-list_task-list op-uc-list">
                          <li class="op-uc-list--item_task op-uc-list--item">
                            <label><input type="checkbox" class="op-uc-list--task-checkbox" disabled>
                              <code class="op-uc-code">asdf</code>
                            </label>
                          </li>
                        </ul>
                      </td>
                      <td class="op-uc-table--cell">
                        <ul class="op-uc-list_task-list op-uc-list">
                          <li class="op-uc-list--item_task op-uc-list--item">
                            <label><input type="checkbox" class="op-uc-list--task-checkbox" disabled>
                              <a class="op-uc-link" target="_top" href="https://example.com/" rel="noopener noreferrer nofollow">
                                asdfasd
                                <span> asdf</span>
                              </a>
                            </label>
                          </li>
                        </ul>
                      </td>
                      <td class="op-uc-table--cell">
                        <ul class="op-uc-list_task-list op-uc-list">
                          <li class="op-uc-list--item_task op-uc-list--item">
                            <label><input type="checkbox" class="op-uc-list--task-checkbox" disabled> asdfasdf</label>
                          </li>
                        </ul>
                      </td>
                    </tr>
                    <tr class="op-uc-table--row">
                      <td class="op-uc-table--cell">
                        <ul class="op-uc-list_task-list op-uc-list">
                          <li class="op-uc-list--item_task op-uc-list--item">
                            <label><input type="checkbox" class="op-uc-list--task-checkbox" disabled aria-label="Incomplete task"> </label>
                          </li>
                        </ul>
                      </td>
                      <td class="op-uc-table--cell">
                        <ul class="op-uc-list_task-list op-uc-list">
                          <li class="op-uc-list--item_task op-uc-list--item">
                            <label><input type="checkbox" class="op-uc-list--task-checkbox" disabled>
                              <strong></strong>
                              <span><strong>asdf</strong></span>
                            </label>
                          </li>
                        </ul>
                      </td>
                      <td class="op-uc-table--cell">
                        <ul class="op-uc-list_task-list op-uc-list">
                          <li class="op-uc-list--item_task op-uc-list--item">
                            <label><input type="checkbox" class="op-uc-list--task-checkbox" disabled aria-label="Incomplete task"> </label>
                          </li>
                        </ul>
                      </td>
                    </tr>
                  </tbody>
                </table>
              </div>
            </figure>
          EXPECTED
        end
      end
    end

    context "in a table and with a link on second place" do
      it_behaves_like "format_text produces" do
        let(:raw) do
          <<~RAW
            <table>
              <tbody>
                <tr>
                  <td>asdf</td>
                  <td>asdfasdf</td>
                </tr>
                <tr>
                  <td>
                    <ul class="op-uc-list op-uc-list_task-list">
                      <li>
                        <label class="op-uc-list__label">
                          <input type="checkbox" disabled="disabled">
                          <span class="op-uc-list__label__description">asdfasdfasdf </span>
                        </label>
                        <a class="op-uc-link" target="_top" href="https://example.com/">
                          <label class="op-uc-list__label">
                            <span class="op-uc-list__label__description">foobar</span>
                          </label>
                        </a>
                      </li>
                    </ul>
                  </td>
                  <td></td>
                </tr>
              </tbody>
            </table>
          RAW
        end

        let(:expected) do
          <<~EXPECTED
            <figure class="op-uc-figure">#{' '}
              <div class="op-uc-figure--content">
                <table class="op-uc-table">
                  <tbody>
                    <tr class="op-uc-table--row">
                      <td class="op-uc-table--cell">asdf</td>
                      <td class="op-uc-table--cell">asdfasdf</td>
                    </tr>
                    <tr class="op-uc-table--row">
                      <td class="op-uc-table--cell">
                        <ul class="op-uc-list_task-list op-uc-list">
                          <li class="op-uc-list--item_task op-uc-list--item">
                            <label><input type="checkbox" class="op-uc-list--task-checkbox" disabled> asdfasdfasdf
                              <a class="op-uc-link" href="https://example.com/" target="_top" rel="noopener noreferrer nofollow">
                                <span>foobar</span>
                              </a>
                            </label>
                          </li>
                        </ul>
                      </td>
                      <td class="op-uc-table--cell"></td>
                    </tr>
                  </tbody>
                </table>
              </div>
            </figure>
          EXPECTED
        end
      end
    end
  end
end
