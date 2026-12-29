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

# Generators look up `lib/templates` when their class is defined.
Rails.application.load_generators
require "generators/view_component/component/component_generator"

RSpec.describe ViewComponent::Generators::ComponentGenerator do
  let(:destination) { Pathname.new(Dir.mktmpdir) }

  after { FileUtils.remove_entry(destination) }

  def run_generator(*args)
    expect { described_class.start(args, destination_root: destination.to_s) }.to output.to_stdout
  end

  def generated_files
    destination.glob("**/*").select(&:file?).map { |file| file.relative_path_from(destination).to_s }
  end

  def read(path)
    destination.join(path).read
  end

  it "generates a component, a template beside it, a spec and a Lookbook preview" do
    run_generator("generator_example", "title")

    expect(generated_files).to contain_exactly(
      "app/components/generator_example_component.rb",
      "app/components/generator_example_component.html.erb",
      "spec/components/generator_example_component_spec.rb",
      "lookbook/previews/generator_example_component_preview.rb"
    )
    expect(generated_files.map { read(it) }).to all(include("-- copyright", "See COPYRIGHT and LICENSE files"))
    expect(read("app/components/generator_example_component.html.erb")).not_to include("data-controller")
    expect(read("app/components/generator_example_component.rb")).to end_with(<<~RUBY)
      class GeneratorExampleComponent < ApplicationComponent
        def initialize(title:)
          @title = title
        end
      end
    RUBY
    expect(read("spec/components/generator_example_component_spec.rb")).to include('render_component(title: "title")')
    expect(read("lookbook/previews/generator_example_component_preview.rb")).to end_with(<<~RUBY)
      # @logical_path OpenProject/Common
      # @label Generator example
      class GeneratorExampleComponentPreview < ViewComponent::Preview
        def default
          render(GeneratorExampleComponent.new(title: "title"))
        end
      end
    RUBY
  end

  it "nests namespaced classes in modules" do
    run_generator("generator_examples/nested/badge")

    expect(read("app/components/generator_examples/nested/badge_component.rb")).to end_with(<<~RUBY)
      module GeneratorExamples
        module Nested
          class BadgeComponent < ApplicationComponent
          end
        end
      end
    RUBY
    expect(read("lookbook/previews/generator_examples/nested/badge_component_preview.rb"))
      .to include("module GeneratorExamples\n  module Nested\n    # @logical_path OpenProject/GeneratorExamples/Nested\n")
  end

  it "reopens a namespace that is a class as a class" do
    run_generator("op_primer/border_box_list_component/generator_example")

    path = "op_primer/border_box_list_component/generator_example_component"
    expect([read("app/components/#{path}.rb"), read("lookbook/previews/#{path}_preview.rb")])
      .to all(include("module OpPrimer\n  class BorderBoxListComponent\n"))
  end

  it "previews the component from the root namespace" do
    run_generator("queries/generator_example")

    expect(read("lookbook/previews/queries/generator_example_component_preview.rb"))
      .to include("render(::Queries::GeneratorExampleComponent.new)")
  end

  it "uses the constant names that the autoloader expects" do
    run_generator("work_packages/exports/pdf/generator_example")

    path = "work_packages/exports/pdf/generator_example_component"
    expect([read("app/components/#{path}.rb"), read("lookbook/previews/#{path}_preview.rb")])
      .to all(include("    module PDF\n"))
    expect(read("lookbook/previews/#{path}_preview.rb"))
      .to include("@logical_path OpenProject/WorkPackages/Exports/PDF\n",
                  "render(::WorkPackages::Exports::PDF::GeneratorExampleComponent.new)")
    expect(read("spec/components/#{path}_spec.rb"))
      .to include("RSpec.describe WorkPackages::Exports::PDF::GeneratorExampleComponent,")
  end

  it "does not repeat the component suffix" do
    run_generator("GeneratorExampleComponent")

    expect(generated_files).to include("app/components/generator_example_component.rb")
  end

  context "with --skip-suffix" do
    it "uses the preview constant name that the autoloader expects" do
      run_generator("generator_examples/rss", "--skip-suffix")

      expect(read("lookbook/previews/generator_examples/rss_preview.rb"))
        .to include("class RssPreview <", "render(::GeneratorExamples::RSS.new)")
    end

    it "rejects a constant that exists under the name that the autoloader expects" do
      expect { described_class.start(%w[token/rss --skip-suffix], destination_root: destination.to_s, debug: true) }
        .to raise_error(Rails::Generators::Error, /'Token::RSS' is either already used/)
      expect(generated_files).to be_empty
    end
  end

  context "with --parent" do
    it "passes on all arguments that the component does not declare" do
      run_generator("generator_example", "title", "--parent=RowComponent")

      expect(read("app/components/generator_example_component.rb")).to end_with(<<~RUBY)
        class GeneratorExampleComponent < RowComponent
          def initialize(*, title:, **)
            super(*, **)

            @title = title
          end
        end
      RUBY
    end

    it "inherits from the top-level parent if the component is namespaced" do
      run_generator("generator_examples/badge", "--parent=RowComponent")

      expect(read("app/components/generator_examples/badge_component.rb")).to include("class BadgeComponent < ::RowComponent\n")
    end

    it "accepts a parent that is already prefixed" do
      run_generator("generator_examples/badge", "--parent=::RowComponent")
      run_generator("generator_example", "title", "--parent=::ApplicationComponent")

      expect(read("app/components/generator_examples/badge_component.rb")).to include("class BadgeComponent < ::RowComponent\n")
      expect(read("app/components/generator_example_component.rb"))
        .to include("class GeneratorExampleComponent < ApplicationComponent\n  def initialize(title:)\n")
    end
  end

  context "with --stimulus" do
    it "generates a TypeScript controller where the dynamic loader finds it" do
      run_generator("generator_examples/status_badge", "--stimulus")

      controller = "frontend/src/stimulus/controllers/dynamic/generator-examples/status-badge.controller.ts"
      expect(generated_files.grep(/controller/)).to contain_exactly(controller)
      expect(read(controller)).to end_with(<<~TYPESCRIPT)
        export default class GeneratorExamplesStatusBadgeController extends Controller<HTMLElement> {
          // Add Status badge behavior here
        }
      TYPESCRIPT
      expect(read("app/components/generator_examples/status_badge_component.html.erb"))
        .to include('<div data-controller="generator-examples--status-badge">')
    end

    it "rejects an identifier that is already registered" do
      expect { described_class.start(%w[pattern_input --stimulus], destination_root: destination.to_s, debug: true) }
        .to raise_error(Rails::Generators::Error, /'pattern-input' is already registered in setup\.ts/)
      expect(generated_files).to be_empty
    end

    it "rejects a registered identifier if the Stimulus generator runs on its own" do
      require "generators/view_component/stimulus/stimulus_generator"

      expect do
        ViewComponent::Generators::StimulusGenerator.start(%w[pattern_input], destination_root: destination.to_s, debug: true)
      end.to raise_error(Rails::Generators::Error, /'pattern-input' is already registered in setup\.ts/)
      expect(generated_files).to be_empty
    end

    it "allows a registered identifier without a controller" do
      run_generator("pattern_input")

      expect(generated_files).to include("app/components/pattern_input_component.rb")
    end

    it "keeps the controller when the component is destroyed" do
      run_generator("generator_example", "--stimulus")

      expect do
        described_class.start(%w[generator_example --stimulus], behavior: :revoke, destination_root: destination.to_s)
      end.to output(/keep.*generator-example\.controller\.ts/).to_stdout
      expect(generated_files).to contain_exactly("frontend/src/stimulus/controllers/dynamic/generator-example.controller.ts")
    end
  end

  context "with --call" do
    it "generates a call method instead of a template" do
      run_generator("generator_example", "--call", "--stimulus")

      expect(generated_files.grep(/erb/)).to be_empty
      expect(read("app/components/generator_example_component.rb")).to end_with(<<~RUBY)
        class GeneratorExampleComponent < ApplicationComponent
          def call
            tag.div("Add Generator example content here", data: { controller: "generator-example" })
          end
        end
      RUBY
    end
  end
end
