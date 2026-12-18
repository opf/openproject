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
require "features/work_packages/work_packages_page"
require "features/work_packages/details/inplace_editor/shared_examples"

RSpec.describe "custom field inplace editor", :js do
  let(:user) { create(:admin) }
  let(:type) { create(:type_task, custom_fields:) }
  let(:project) do
    create(:project,
           types: [type])
  end
  let(:custom_fields) { [custom_field] }
  let(:work_package) do
    create(:work_package,
           type:,
           project:,
           custom_values: initial_custom_values)
  end
  let(:wp_page) { Pages::PrimerizedSplitWorkPackage.new(work_package) }

  let(:property_name) { custom_field.attribute_name(:camel_case) }
  let(:field) { wp_page.edit_field(property_name) }

  before do
    login_as(user)

    wp_page.visit!
    wp_page.ensure_page_loaded
  end

  def expect_update(value, update_args)
    wp_field = update_args.delete(:field) { field }

    wp_field.set_value value
    wp_field.submit_by_enter if wp_field.field_type == "input"
    wp_page.expect_toast(**update_args)
    wp_page.dismiss_toaster!
  end

  describe "long text" do
    let(:custom_field) do
      create(:issue_custom_field, :text, name: "LongText")
    end
    let(:field) { TextEditorField.new wp_page, property_name }
    let(:initial_custom_values) { { custom_field.id => "foo" } }

    it "can cancel through the button only" do
      # Activate the field
      field.activate!

      # Pressing escape does nothing here
      field.cancel_by_escape
      field.expect_active!

      # Cancelling through the action panel
      field.cancel_by_click
      field.expect_inactive!
    end

    it_behaves_like "a workpackage autocomplete field"
    it_behaves_like "not a principal autocomplete field"

    context "with a value longer than the screen" do
      let(:initial_custom_values) do
        { custom_field.id => (1..80).map { |i| "Paragraph #{i}" }.join("\n\n") }
      end

      it "keeps the editor toolbar in view while scrolling" do
        field.activate!
        field.expect_active!

        toolbar_top, scroller_top = page.evaluate_script(<<~JS)
          (() => {
            const editable = document.querySelector('.#{property_name} .ck-editor__editable');
            let scroller = editable.parentElement;
            while (scroller && !(scroller.scrollHeight > scroller.clientHeight &&
                                 /auto|scroll/.test(getComputedStyle(scroller).overflowY))) {
              scroller = scroller.parentElement;
            }
            const box = editable.getBoundingClientRect();
            scroller.scrollTop += box.top - scroller.getBoundingClientRect().top + (box.height / 2);
            const toolbar = editable.closest('.document-editor').querySelector('.document-editor__toolbar');
            return [toolbar.getBoundingClientRect().top, scroller.getBoundingClientRect().top];
          })()
        JS

        expect(toolbar_top).to be >= scroller_top - 1
      end
    end
  end

  describe "custom field lists" do
    let(:custom_field1) do
      create(:list_wp_custom_field,
             is_required: false,
             possible_values: %w(foo bar baz))
    end
    let(:custom_field2) do
      create(:list_wp_custom_field,
             is_required: false,
             possible_values: %w(X Y Z))
    end

    let(:custom_fields) { [custom_field1, custom_field2] }
    let(:field1) do
      f = wp_page.custom_edit_field(custom_field1)
      f.field_type = "create-autocompleter"
      f
    end
    let(:field2) do
      f = wp_page.custom_edit_field(custom_field2)
      f.field_type = "create-autocompleter"
      f
    end
    let(:initial_custom_values) { {} }

    def custom_value(value)
      CustomOption.find_by(value:).try(:id)
    end

    it "properly updates both values" do
      field1.activate!
      expect_update "bar",
                    message: I18n.t("js.notice_successful_update"),
                    field: field1

      field2.activate!
      expect_update "Y",
                    message: I18n.t("js.notice_successful_update"),
                    field: field2

      wp_page.expect_attributes "customField#{custom_field1.id}": "bar",
                                "customField#{custom_field2.id}": "Y"

      field1.activate!
      expect(field1.input_element).to have_text "bar"

      field1.cancel_by_escape

      field2.activate!
      expect(field2.input_element).to have_text "Y"

      expect_update "X",
                    message: I18n.t("js.notice_successful_update"),
                    field: field2

      wp_page.expect_attributes "customField#{custom_field1.id}": "bar",
                                "customField#{custom_field2.id}": "X"
    end
  end

  describe "integer type" do
    let(:custom_field) do
      create(:issue_custom_field, :integer, args.merge(name: "MyNumber"))
    end
    let(:initial_custom_values) { { custom_field.id => 123 } }

    context "with value bounds" do
      let(:args) do
        { min_value: -5, max_value: 100 }
      end

      it "renders errors for invalid entries" do
        field.activate!
        # exceeding the maximum value
        expect_update "101",
                      type: :error,
                      message: "MyNumber must be less than or equal to 100."

        # below the minimum value
        expect_update "-6",
                      type: :error,
                      message: "MyNumber must be greater than or equal to -5."

        # correct value: a negative value inside the bounds
        expect_update "-5",
                      message: I18n.t("js.notice_successful_update")
        wp_page.expect_attributes property_name => "-5"

        # Activate the field once more
        field.activate!

        # Correct value
        expect_update "99",
                      message: I18n.t("js.notice_successful_update")
        wp_page.expect_attributes property_name => "99"
      end
    end

    context "with no restrictions" do
      let(:args) { {} }

      it "renders errors for invalid entries" do
        # Valid input
        field.activate!
        expect_update "9999999999",
                      message: I18n.t("js.notice_successful_update")
        wp_page.expect_attributes property_name => "9999999999"

        # Remove value
        field.activate!
        expect_update "",
                      message: I18n.t("js.notice_successful_update")
        wp_page.expect_attributes property_name => "-"

        # Zero value
        field.activate_edition
        expect_update "0",
                      message: I18n.t("js.notice_successful_update")
        wp_page.expect_attributes property_name => "0"
      end
    end

    context "when required" do
      let(:args) { { is_required: true } }

      it "renders errors for invalid entries" do
        # Invalid input (non-digit)
        field.activate!
        field.set_value ""
        field.expect_invalid

        field.save!

        work_package.reload
        expect(work_package.send(custom_field.attribute_getter)).to eq 123
      end
    end
  end

  describe "float type" do
    let(:custom_field) do
      create(:float_wp_custom_field, args.merge(name: "MyFloat"))
    end
    let(:args) { {} }
    let(:initial_custom_values) { { custom_field.id => 123.50 } }

    context "with zero value" do
      let(:user) { create(:admin, language: "en") }
      let(:initial_custom_values) { { custom_field.id => 0 } }

      it "displays the zero (Regression #37157)" do
        field.expect_state_text "0"
      end
    end

    context "with english locale" do
      let(:user) { create(:admin, language: "en") }

      it "displays the float with english locale and allows editing" do
        field.expect_state_text "123.5"
        field.update "10000.55"
        field.expect_state_text "10,000.55"

        work_package.reload
        expect(work_package.custom_value_for(custom_field).typed_value).to eq 10000.55
      end
    end

    context "with decimal value bounds" do
      let(:user) { create(:admin, language: "en") }
      let(:args) { { min_value: 0.1234, max_value: 10.25 } }
      let(:initial_custom_values) { { custom_field.id => 1.5 } }

      it "renders errors for invalid entries" do
        field.activate!
        expect_update "10.26",
                      type: :error,
                      message: "MyFloat must be less than or equal to 10.25."

        expect_update "0.1233",
                      type: :error,
                      message: "MyFloat must be greater than or equal to 0.1234."

        expect_update "0.1234",
                      message: I18n.t("js.notice_successful_update")

        work_package.reload
        expect(work_package.custom_value_for(custom_field).typed_value).to eq 0.1234
      end
    end

    context "with german locale",
            driver: :firefox_de do
      let(:user) { create(:admin, language: "de") }

      it "displays the float with german locale and allows editing" do
        field.expect_state_text "123,5"
        field.update "10000,55"
        field.expect_state_text "10.000,55"

        work_package.reload
        expect(work_package.custom_value_for(custom_field).typed_value).to eq 10000.55
      end
    end
  end

  describe "link text" do
    let(:custom_field) do
      create(:link_wp_custom_field, :link, name: "My Link")
    end
    let(:initial_custom_values) { {} }

    it "can set a link" do
      # Activate the field
      field.expect_state_text "-"
      field.update "http://example.com"

      field.expect_state_text "http://example.com"
      expect(field.display_element).to have_link("http://example.com", href: "http://example.com")

      field.update "bogus", expect_failure: true

      wp_page.expect_toast message: "My Link is not a valid URL", type: "error"

      field.set_value "community.openproject.org"
      field.save!

      field.expect_state_text "http://community.openproject.org"
      expect(field.display_element).to have_link("http://community.openproject.org",
                                                 href: "http://community.openproject.org")
    end
  end
end
