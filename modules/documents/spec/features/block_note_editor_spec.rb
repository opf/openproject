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

RSpec.describe "BlockNote editor rendering", :js, :selenium, with_settings: { real_time_text_collaboration_enabled: true } do
  include_context "with hocuspocus"
  include FormFields::Primerized::BlockNoteEditorBrowserActions

  let(:admin) { create(:admin) }
  let(:document) { create(:document, :collaborative) }
  let(:editor) { FormFields::Primerized::BlockNoteEditorInput.new }

  before do
    login_as(admin)
  end

  it "renders the BlockNote editor in the users locale" do
    admin.update!(language: "de")
    visit document_path(document)

    expect(page).to have_test_selector("blocknote-document-description")
    expect(editor.content).not_to include("Überschrift")

    editor.open_command_dialog
    expect(editor.content).to include("Überschrift")
  end

  it "renders the BlockNote editor in english if the users locale is not available for BlockNote" do
    admin.update!(language: "af")
    visit document_path(document)

    expect(page).to have_test_selector("blocknote-document-description")
    expect(editor.content).not_to include("Heading")

    editor.open_command_dialog
    expect(editor.content).to include("Heading")
  end

  it "hands the project of the document to the editor, so a work package can be created in it" do
    visit document_path(document)

    expect(page).to have_test_selector("blocknote-document-description")
    expect(find("op-block-note", visible: :all)["project-id"]).to eq(document.project_id.to_s)
  end

  it "loads the BlockNote styles into the page for the mobile formatting toolbar rendered outside the editor" do
    visit document_path(document)
    expect(page).to have_test_selector("blocknote-document-description")

    blocknote_stylesheet_url = find("op-block-note", visible: :all)["blocknote-stylesheet-url"]
    expect(page).to have_css("head link[rel='stylesheet'][href='#{blocknote_stylesheet_url}']", visible: :all, count: 1)
  end

  it "formats tables with header rows, cell colors and merged cells" do
    visit document_path(document)
    expect(page).to have_test_selector("blocknote-document-description")

    editor.insert_table
    send_keys("Name", :tab, "Status", :tab, "Owner")

    editor.open_table_row_menu
    editor.click_table_menu_item("Header row")
    expect(editor.element).to have_css("table th", count: 3)

    editor.open_table_cell_menu(editor.element.find("table th", text: "Status"))
    editor.pick_table_cell_color("Blue", background: true)
    editor.open_table_cell_menu(editor.element.find("table th", text: "Owner"))
    editor.pick_table_cell_color("Red")

    editor.element.first("table td").click
    send_keys(%i[shift right])
    editor.click_formatting_toolbar_button("Merge cells")

    page.refresh
    expect(page).to have_test_selector("blocknote-document-description")
    expect(editor.element).to have_css("table th", count: 3)
    expect(editor.element).to have_css("table th[data-background-color='blue']", text: "Status")
    expect(editor.element).to have_css("table th[data-text-color='red']", text: "Owner")
    expect(editor.element).to have_css("table td[colspan='2']")
  end

  context "when real time text collaboration is disabled",
          with_settings: { real_time_text_collaboration_enabled: false } do
    it "does not render the BlockNote editor" do
      visit document_path(document)

      expect(page).to have_no_test_selector("blocknote-document-description")
      expect(page).to have_test_selector(
        "collaboration-disabled-notice",
        text: "Unable to open document because real-time text collaboration is disabled. " \
              "Please contact your administrator to enable real-time text collaboration " \
              "if you want to access this document."
      )
    end
  end

  context "when a heading is the very first block of a document (COMMS-909)" do
    # A BlockNote/Yjs collaboration-bootstrap race leaves the first block rendered
    # at the wrong font-size until the next transaction (e.g. a click) recomputes it.
    # It only reproduces on a genuine fresh editor mount of an already-persisted
    # document.
    it "renders the heading at full size immediately on reload, without needing a click" do
      visit document_path(document)
      expect(page).to have_test_selector("blocknote-document-description")

      editor.fill_in("# Test heading")
      editor.element.send_keys(:enter)
      editor.fill_in("Some text here")
      wait_for { document.reload.content_binary }.to be_present

      visit home_path
      visit document_path(document)

      expect(page).to have_test_selector("blocknote-document-description")
      wait_for { editor.content }.to have_text("Test heading")

      # No click between the reload and here, since a click would trigger re-rendering (and with that "fix" the font size).
      wait_for { editor.heading_to_paragraph_font_size_ratio }.to be > 2
    end
  end

  context "when inserting math formulas" do
    it "renders a block equation and stores its LaTeX as a $$ block" do
      visit document_path(document)
      expect(page).to have_test_selector("blocknote-document-description")

      editor.insert_block_equation("a^2 + b^2 = c^2")

      expect(editor.element).to have_css("[data-content-type='mathBlock'] .katex-html")
      expect(editor).to be_katex_stylesheet_applied
      editor.wait_for_autosave { document.reload.description&.include?("$$\na^2 + b^2 = c^2\n$$") }
    end

    it "renders an inline equation and stores its LaTeX as a $ span" do
      visit document_path(document)
      expect(page).to have_test_selector("blocknote-document-description")

      editor.fill_in("Euler ")
      editor.insert_inline_equation("e^{i\\pi} + 1 = 0")

      expect(editor.element).to have_css("[data-content-type='paragraph'] .katex-html")
      editor.wait_for_autosave { document.reload.description&.include?("Euler $e^{i\\pi} + 1 = 0$") }
    end
  end

  it "highlights the syntax of a code block in the chosen language and stores the language" do
    visit document_path(document)
    expect(page).to have_test_selector("blocknote-document-description")

    editor.insert_code_block("puts 'hello'", language: "Ruby")

    expect(editor.element).to have_css("[data-content-type='codeBlock'] code span[style*='--shiki']")
    expect(editor.code_block_language_picker_background).to start_with("rgba(0, 0, 0, 0) none")
    editor.wait_for_autosave { document.reload.description&.include?("```ruby\nputs 'hello'\n```") }
  end

  it "renders a Mermaid diagram and stores its source as a mermaid code block" do
    visit document_path(document)
    expect(page).to have_test_selector("blocknote-document-description")

    editor.insert_diagram

    expect(editor.element).to have_css("[data-content-type='diagram'] svg")
    editor.wait_for_autosave do
      document.reload.description&.include?("```mermaid\ngraph TD\n    A[Start] --> B[Stop]\n```")
    end
  end

  it "renders a Mermaid diagram without running the scripts in its source" do
    visit document_path(document)
    expect(page).to have_test_selector("blocknote-document-description")
    page.execute_script("window.mermaidXssCalls = []; window.mermaidXss = () => window.mermaidXssCalls.push('called');")

    malicious_lines = [
      'C["<img src=x onerror=mermaidXss()>"]',
      'D["<script>mermaidXss()</script>"]',
      "click A call mermaidXss()",
      'click B href "javascript:mermaidXss()"'
    ]
    editor.insert_diagram(malicious_lines.map { |line| "\n#{line}" }.join)

    diagram = editor.element.find("[data-content-type='diagram']")
    expect(diagram).to have_css("svg g[id*='flowchart-D-']")
    expect(diagram).to have_no_css("img, script, foreignObject, [onerror]")
    expect(diagram).to have_no_css("a[href^='javascript:'], a[*|href^='javascript:']")

    diagram.find("svg g[id*='flowchart-A-']").click
    expect(page.evaluate_script("window.mermaidXssCalls")).to be_empty

    editor.wait_for_autosave do
      document.reload.description&.include?("click B href \"javascript:mermaidXss()\"\n```")
    end
  end

  context "when running with a relative_url_root and non-proxied frontend assets",
          js: false,
          with_env: { "OPENPROJECT_DISABLE_DEV_ASSET_PROXY" => "1" } do
    before do
      allow(Rails.application.config).to receive(:relative_url_root).and_return("/openproject")
    end

    it "renders the BlockNote shadow-DOM stylesheet urls prefixed with the relative url root" do
      visit document_path(document)

      block_note_element = find("op-block-note", visible: :all)
      expect(block_note_element["blocknote-stylesheet-url"])
        .to match(%r{\A/openproject/assets/frontend/blocknote(.*)\.css\z})
      expect(block_note_element["shadow-dom-stylesheet-url"])
        .to match(%r{\A/openproject/assets/frontend/styles(.*)\.css\z})
    end
  end

  describe "with blocknote-extensions" do
    it "renders the BlockNote editor with custom menu entries for work package linking" do
      visit document_path(document)

      expect(page).to have_test_selector("blocknote-document-description")
      editor.fill_in("/openproject")
      expect(editor.content).to have_text("Link existing work package")
    end

    it "orders results of the work package search by updated at DESC" do
      create(:work_package, project: document.project, subject: "BBB test", updated_at: 4.hours.ago)
      create(:work_package, project: document.project, subject: "AAA test", updated_at: 2.hours.ago)
      create(:work_package, project: document.project, subject: "CCC test", updated_at: 3.hours.ago)

      visit document_path(document)
      expect(page).to have_test_selector("blocknote-document-description")

      editor.open_add_work_package_dialog
      editor.search_work_package("test")
      editor.wait_for_shadow_content("AAA test") # wait for dropdown to open
      expect(editor.search_results).to eq(["AAA test", "CCC test", "BBB test"])
    end

    context "when inserting work package links into the editor" do
      let(:status) { create(:status, name: "Open") }
      let(:type) { create(:type, name: "Life Goals") }
      let!(:work_package) do
        create(:work_package,
               project: document.project,
               subject: "pet a tiger",
               status:,
               type:)
      end

      it "inserts link work package cards with slash command" do
        visit document_path(document)
        expect(page).to have_test_selector("blocknote-document-description")

        editor.open_add_work_package_dialog
        editor.search_and_select_work_package("tiger", "pet a tiger")

        wait_for { editor.search_popover_open? }.to be(false) # search dialog is closed
        expect(editor.element).to have_no_text("Loading")
        expect(editor.element.text).to match(/LIFE GOALS\s*#{work_package.formatted_id}\s*Open\s*pet a tiger/)

        # Capybara's have_link seems not to work in a shadow dom, so it's tested via the property
        expect(editor.element.find_link(text: "pet a tiger").native.property("href"))
          .to end_with("/wp/#{work_package.display_id}")

        editor.wait_for_autosave { document.reload.description&.include?("[####{work_package.display_id}](https://openproject.local/wp/#{work_package.id})") }
      end

      it "inserts an xxs inline link via # notation" do
        visit document_path(document)
        expect(page).to have_test_selector("blocknote-document-description")

        editor.element.send_keys("#tiger")
        editor.wait_for_shadow_content("pet a tiger")
        send_keys(:enter)
        expect(editor.element).to have_no_text("#tiger") # wait for work package to load

        expect(editor.element).to have_no_text("…") # inline chip loading state
        expect(editor.element.text).to match(/#{work_package.formatted_id}/)
        # xxs chip shows only the ID — no title link

        editor.wait_for_autosave { document.reload.description&.include?("[##{work_package.display_id}](https://openproject.local/wp/#{work_package.id})") }
      end

      it "inserts an xs inline link via ## notation" do
        visit document_path(document)
        expect(page).to have_test_selector("blocknote-document-description")

        editor.element.send_keys("##tiger")
        editor.wait_for_shadow_content("pet a tiger")
        send_keys(:enter)
        expect(editor.element).to have_no_text("##tiger") # wait for work package to load

        expect(editor.element).to have_no_text("…")
        expect(editor.element.text).to match(/#{work_package.formatted_id}LIFE GOALSpet a tiger/)
        # Capybara's have_link seems not to work in a shadow dom, so it's tested via the property
        expect(editor.element.find_link(text: "pet a tiger").native.property("href"))
          .to end_with("/wp/#{work_package.display_id}")

        editor.wait_for_autosave { document.reload.description&.include?("[###{work_package.display_id}](https://openproject.local/wp/#{work_package.id})") }
      end

      it "inserts an s inline link via ### notation" do
        visit document_path(document)
        expect(page).to have_test_selector("blocknote-document-description")

        editor.element.send_keys("###tiger")
        editor.wait_for_shadow_content("pet a tiger")
        send_keys(:enter)
        expect(editor.element).to have_no_text("###tiger") # wait for work package to load

        expect(editor.element).to have_no_text("…")
        expect(editor.element.text).to match(/#{work_package.formatted_id}LIFE GOALSOpenpet a tiger/)
        # Capybara's have_link seems not to work in a shadow dom, so it's tested via the property
        expect(editor.element.find_link(text: "pet a tiger").native.property("href"))
          .to end_with("/wp/#{work_package.display_id}")

        editor.wait_for_autosave { document.reload.description&.include?("####{work_package.display_id}") }
      end

      it "inserts a block card via #### notation" do
        visit document_path(document)
        expect(page).to have_test_selector("blocknote-document-description")

        editor.element.send_keys("####tiger")
        editor.wait_for_shadow_content("pet a tiger")
        send_keys(:enter)
        expect(editor.element).to have_no_text("####tiger") # wait for work package to load

        expect(editor.element).to have_no_text("Loading") # the card's loading state, not the chip's "…"
        # A card leads with the type, where every inline chip leads with the ID
        expect(editor.element.text).to match(/LIFE GOALS\s*#{work_package.formatted_id}\s*Open\s*pet a tiger/)
        # Capybara's have_link seems not to work in a shadow dom, so it's tested via the property
        expect(editor.element.find_link(text: "pet a tiger").native.property("href"))
          .to end_with("/wp/#{work_package.display_id}")

        editor.wait_for_autosave do
          document.reload.description
            &.include?("[####{work_package.display_id}](https://openproject.local/wp/#{work_package.id})")
        end
      end

      it "does not search for work packages past #### notation" do
        visit document_path(document)
        expect(page).to have_test_selector("blocknote-document-description")

        editor.element.send_keys("#####tiger")
        # With a menu open this would pick a work package; with none it breaks the
        # line, and by the time the next words render a search would have answered.
        send_keys(:enter)
        send_keys("still typing")

        expect(editor.element).to have_text("still typing")
        expect(editor.element).to have_text("#####tiger")
        expect(editor.element).to have_no_text("pet a tiger")
      end

      it "allows deleting text with Backspace after inserting an inline work package link (bugfix STC-806)" do
        visit document_path(document)
        expect(page).to have_test_selector("blocknote-document-description")

        editor.element.send_keys("#tiger")
        editor.wait_for_shadow_content("pet a tiger")
        send_keys(:enter)
        expect(editor.element).to have_no_text("#tiger")
        expect(editor.element).to have_no_text("…")
        expect(editor.element).to have_text(/#{work_package.formatted_id}/)

        # Type right after the chip and delete it again with Backspace. Do NOT click / move the caret
        # first — the bug only manifested when typing immediately after insertion (moving the caret
        # elsewhere "fixed" it). send_keys (session-level) targets the already-focused editor.
        send_keys("abc")
        expect(editor.element).to have_text("abc")

        send_keys(:backspace, :backspace, :backspace)

        expect(editor.element).to have_no_text("abc")
        expect(editor.element).to have_text(/#{work_package.formatted_id}/)
      end

      describe "CTRL-Z undo behavior" do
        it "undoes typed text with CTRL-Z" do
          visit document_path(document)
          expect(page).to have_test_selector("blocknote-document-description")

          editor.fill_in("X")
          expect(editor.element).to have_text("X")

          editor.undo

          expect(editor.element).to have_no_text("X")
        end

        it "undoes an inline work package chip inserted via # notation with CTRL-Z" do
          visit document_path(document)
          expect(page).to have_test_selector("blocknote-document-description")

          editor.element.send_keys("#tiger")
          editor.wait_for_shadow_content("pet a tiger")
          send_keys(:enter)
          expect(editor.element).to have_no_text("#tiger") # chip replaced autocomplete text

          expect(editor.element).to have_no_text("…") # chip finished loading
          expect(editor.element).to have_text(/#{work_package.formatted_id}/)

          editor.undo

          expect(editor.element).to have_no_text(/#{work_package.formatted_id}/)
        end
      end
    end

    context "when inserting a work package attribute" do
      let(:status) { create(:status, name: "Open") }
      let!(:work_package) do
        create(:work_package,
               project: document.project,
               subject: "pet a tiger",
               status:,
               description: "Bring **treats** for the tiger")
      end

      def pick_attribute(name)
        fill_in "Work package", with: "tiger"
        find("[role='option']", text: "pet a tiger").click
        find_field("Attribute").click
        find("[role='option']", exact_text: name).click
      end

      it "inserts the chosen attribute, which the document saves as an attribute macro" do
        visit document_path(document)
        expect(page).to have_test_selector("blocknote-document-description")

        editor.open_insert_attribute_dialog
        within editor.insert_attribute_dialog do
          pick_attribute("Status")
          click_on "Label + value"
          expect(page).to have_text("Status: Open")

          click_on "Insert"
        end

        expect(editor.element).to have_text("Status: Open")
        macro = %(workPackageLabel:#{work_package.display_id}:"status": workPackageValue:#{work_package.display_id}:"status")
        editor.wait_for_autosave { document.reload.description&.include?(macro) }
      end

      it "inserts the description as a block" do
        visit document_path(document)
        expect(page).to have_test_selector("blocknote-document-description")

        editor.open_insert_attribute_dialog
        within editor.insert_attribute_dialog do
          pick_attribute("Description")
          click_on "Insert"
        end

        expect(editor.element).to have_text("Bring treats for the tiger")
        macro = %(workPackageValue:#{work_package.display_id}:"description")
        editor.wait_for_autosave { document.reload.description&.include?(macro) }
      end
    end

    context "when inserting a project attribute" do
      let(:project) do
        create(:project, name: "Tiger rescue", status_code: :on_track, description: "Find a **home** for every tiger")
      end
      let(:document) { create(:document, :collaborative, project:) }

      def pick_attribute(name)
        fill_in "Project", with: "tiger"
        find("[role='treeitem']", text: "Tiger rescue").click
        find_field("Attribute").click
        find("[role='option']", exact_text: name).click
      end

      it "inserts the chosen attribute, which the document saves as an attribute macro" do
        visit document_path(document)
        expect(page).to have_test_selector("blocknote-document-description")

        editor.open_insert_project_attribute_dialog
        within editor.insert_project_attribute_dialog do
          pick_attribute("Status")
          click_on "Label + value"
          expect(page).to have_text("Status: On track")

          click_on "Insert"
        end

        expect(editor.element).to have_text("Status: On track")
        macro = %(projectLabel:#{project.identifier}:"status": projectValue:#{project.identifier}:"status")
        editor.wait_for_autosave { document.reload.description&.include?(macro) }
      end

      it "inserts the description as a block" do
        visit document_path(document)
        expect(page).to have_test_selector("blocknote-document-description")

        editor.open_insert_project_attribute_dialog
        within editor.insert_project_attribute_dialog do
          pick_attribute("Description")
          click_on "Insert"
        end

        expect(editor.element).to have_text("Find a home for every tiger")
        macro = %(projectValue:#{project.identifier}:"description")
        editor.wait_for_autosave { document.reload.description&.include?(macro) }
      end
    end

    context "when creating a work package from the document" do
      let(:type) { create(:type_task) }
      let(:project) { create(:project, name: "Documented project", types: [create(:type_bug), type]) }
      let(:document) { create(:document, :collaborative, project:) }
      let!(:release_note) do
        create(:string_wp_custom_field, name: "Release note", is_required: true, types: [type])
      end
      let!(:default_status) { create(:status, is_default: true) }
      let!(:default_priority) { create(:priority, is_default: true) }
      let!(:other_project) { create(:project, name: "Another project", types: [type]) }

      it "creates it in the project of the document, with the fields the chosen type requires" do
        visit document_path(document)
        expect(page).to have_test_selector("blocknote-document-description")

        editor.open_create_work_package_dialog

        within editor.create_work_package_form do
          expect(page).to have_field("Project", with: project.name)

          find_field("Type").click
          find("[role='option']", text: type.name).click
          fill_in "Subject", with: "Write the release notes"
          fill_in "Release note", with: "16.0"

          click_on "Create"
        end

        expect(page).to have_no_css("[data-testid='create-wp-modal']")
        expect(editor.element).to have_text("Write the release notes")

        work_package = WorkPackage.last
        expect(work_package.project).to eq(project)
        expect(work_package.type).to eq(type)
        expect(work_package.subject).to eq("Write the release notes")
        expect(work_package.custom_value_for(release_note).value).to eq("16.0")
      end
    end

    context "when creating a work package from a text selection" do
      let(:type) { create(:type_task) }
      let(:project) { create(:project, name: "Documented project", types: [type]) }
      let(:document) { create(:document, :collaborative, project:, description: "") }
      let!(:default_status) { create(:status, is_default: true) }
      let!(:default_priority) { create(:priority, is_default: true) }

      it "names the work package after the selected text and links it in its place" do
        expect(WorkPackage.where(subject: "Write the release notes")).not_to exist

        visit document_path(document)
        expect(page).to have_test_selector("blocknote-document-description")

        editor.fill_in("Write the release notes")
        select_to_line_start
        editor.click_formatting_toolbar_button("Create work package")

        within editor.create_work_package_form do
          expect(page).to have_field("Subject", with: "Write the release notes")

          find_field("Type").click
          find("[role='option']", text: type.name).click

          click_on "Create"
        end

        expect(page).to have_no_css("[data-testid='create-wp-modal']")

        work_package = WorkPackage.find_by(subject: "Write the release notes")
        expect(work_package).to be_present
        expect(work_package.project).to eq(project)

        expect(editor.element.find_link(text: "Write the release notes").native.property("href"))
          .to end_with("/wp/#{work_package.display_id}")
      end
    end
  end
end
