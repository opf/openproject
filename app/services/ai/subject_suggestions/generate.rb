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

module AI
  module SubjectSuggestions
    class Generate
      TIMEOUT = 30
      SEEDED_PROMPT_REFERENCE = "default_ai_action_suggest_subject"
      WORK_PACKAGE_CONTENT = <<~TEXT
        WORK PACKAGE CONTENT
        The text is the content of a work package: its type, its description and further text fields.
        Use the type as a hint for what the work package is, and do not repeat the type name in the subject.
      TEXT
      LANGUAGE = <<~TEXT
        LANGUAGE
        The subject is always in the language of the user's text. Decide that language first,
        from the sentences of the description and the text fields themselves.
        - Ignore the labels ("Type", "Description", field names), the type name, product names
          and technical terms such as Export, CSV, Excel, Gantt, API or Login. They do not tell the language.
        - These instructions and their examples are in English. That never makes the subject English.
        - Never translate the text. French text gets a French subject, Spanish text a Spanish one,
          Italian text an Italian one, German text a German one, and so on.
        - If the text mixes languages, use the language most of its words are in.
        Examples:
        - "La page d'accueil se charge très lentement depuis la mise à jour."
          gives "Chargement lent de la page d'accueil"
        - "No se pueden borrar comentarios en las tareas archivadas."
          gives "Permitir borrar comentarios en tareas archivadas"
        - "Le notifiche email arrivano due volte."
          gives "Notifiche email inviate due volte"
        - "Archivierte Projekte fehlen in der Projektliste."
          gives "Archivierte Projekte in der Projektliste anzeigen"
        - "Drucken geht nicht" gives "Drucken funktioniert nicht"
      TEXT
      CLOSING = "Return only the subject line, in the language of the user's text."

      def self.system_prompt
        @system_prompt ||= begin
          intro, rules = seeded_prompt.strip.split("\n\n", 2)
          [intro, LANGUAGE, rules, WORK_PACKAGE_CONTENT, CLOSING].map(&:strip).join("\n\n")
        end
      end

      def self.seeded_prompt
        Source::SeedDataLoader.get_data(only: "ai_text_actions")
          .each("ai_text_actions")
          .find { |action| action["reference"].to_s.delete_prefix(":") == SEEDED_PROMPT_REFERENCE }
          .fetch("prompt")
      end

      def initialize(context:, form_values: {}, gateway: TextTransforms::Gateway.build,
                     clock: TextTransforms::Execution::MONOTONIC_CLOCK)
        @context = context
        @input = Input.new(context:, form_values:)
        @gateway = gateway
        @clock = clock
      end

      def available?
        TextTransforms::Availability.new(gateway:).assistant.available? && !generated_subject?
      end

      def call
        rejection = rejection_message
        return failure(rejection) if rejection

        subject = PlainSubject.call(complete)
        return failure(error_message(:upstream_error)) if subject.blank?

        ServiceResult.success(result: subject)
      rescue TextTransforms::Errors::Error => e
        failure(error_message(e.reason))
      end

      private

      attr_reader :context, :input, :gateway, :clock

      def rejection_message
        if !available?
          I18n.t("ai.text_transform.errors.not_available")
        elsif input.blank?
          I18n.t("ai.subject_suggestion.errors.no_content")
        elsif input.too_long?
          I18n.t("ai.subject_suggestion.errors.too_long")
        end
      end

      def complete
        deadline = clock.call + TIMEOUT
        gateway.stream(system: self.class.system_prompt, user: input.to_s, timeout: TIMEOUT, deadline:) { nil }
      end

      def generated_subject?
        context.project&.type_variant(context.type)&.replacement_pattern_defined_for?(:subject) || false
      end

      def error_message(reason)
        I18n.t(reason, scope: "ai.text_transform.errors")
      end

      def failure(message)
        ServiceResult.failure(message:)
      end
    end
  end
end
