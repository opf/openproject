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

module OpenProject
  module Llm
    class UnknownFeature < StandardError; end

    # A feature that sends requests to the configured LLM server.
    #
    # Features declare the capabilities they need so the administration UI can
    # tell an administrator which models are usable for which job, and so a
    # feature never silently runs against a model that cannot serve it.
    Feature = Data.define(:key, :kind, :requires, :prefers, :overridable, :own_page, :enabled, :prerequisites,
                          :i18n_scope) do
      def enabled? = enabled.call

      def available? = enabled? && prerequisites.call

      def own_page? = own_page

      def chat? = kind == :chat

      def embedding? = kind == :embedding

      def label = I18n.t("label", scope: i18n_scope)

      def caption = I18n.t("caption", scope: i18n_scope, default: nil)
    end

    # The registry of LLM-consuming features.
    #
    # Required explicitly from open_project/llm.rb, before the autoloaders are
    # set up, because it is populated from initializers; a reloadable constant
    # would lose its registrations on a development reload.
    #
    # The LLM engine registers its own features. Another module registers from
    # its engine:
    #
    #   initializer "openproject_foo.llm_features" do
    #     OpenProject::Llm::Features.register :foo, kind: :chat
    #   end
    module Features
      module_function

      KINDS = %i[chat embedding].freeze

      # Mirrors Llm::Capabilities, which owns the vocabulary and knows how to
      # read published values from the model registry. Duplicated as literals
      # here because this file is loaded before app/ is available.
      CAPABILITIES = {
        chat: %i[function_calling structured_output vision reasoning].freeze,
        embedding: %i[embeddings].freeze
      }.freeze

      def register(key,
                   kind:,
                   requires: [],
                   prefers: [],
                   overridable: false,
                   own_page: false,
                   enabled: -> { true },
                   prerequisites: -> { true },
                   i18n_scope: nil)
        key = key.to_sym
        validate!(key, kind, requires + prefers)

        all[key] = Feature.new(key:, kind:, requires: requires.map(&:to_sym).freeze,
                               prefers: prefers.map(&:to_sym).freeze,
                               overridable:,
                               own_page:,
                               enabled:,
                               prerequisites:,
                               i18n_scope: i18n_scope || "llm.features.#{key}")
      end

      def all = @all ||= {}

      def [](key)
        all.fetch(key.to_sym) { raise UnknownFeature, key.to_s }
      end

      def registered?(key) = all.key?(key.to_sym)

      # Features whose own toggle is on. A feature that is switched off keeps its
      # stored binding: flipping a flag must not lose an administrator's choice.
      def enabled = all.values.select(&:enabled?)

      # Features that can run right now: enabled, and their prerequisites are met.
      def available = all.values.select(&:available?)

      # A feature with an administration page of its own is configured there.
      def on_configuration_tab = enabled.reject(&:own_page?)

      def for_kind(kind) = enabled.select { |feature| feature.kind == kind }

      def validate!(key, kind, capabilities)
        raise ArgumentError, "unknown kind #{kind.inspect}" unless KINDS.include?(kind)
        raise ArgumentError, "LLM feature #{key} is already registered" if all.key?(key)

        unknown = capabilities.map(&:to_sym) - CAPABILITIES.fetch(kind)
        return if unknown.empty?

        raise ArgumentError, "#{unknown.join(', ')} not valid for a #{kind} feature"
      end
    end
  end
end
