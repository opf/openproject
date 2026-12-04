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

class ConvertGithubPullRequestMacros < ActiveRecord::Migration[8.1]
  MACRO = %r{<macro\s[^>]*\bclass="[^"]*\bgithub_pull_request\b[^"]*"[^>]*>\s*</macro>}
  STATES = %w[closed merged opened ready_for_review referenced].freeze

  class MigrationJournal < ApplicationRecord
    self.table_name = "journals"
  end

  def up
    return unless table_exists?(:github_pull_requests)

    pattern = "%#{MigrationJournal.sanitize_sql_like('github_pull_request')}%"
    MigrationJournal.where("notes LIKE ?", pattern).find_in_batches do |journals|
      pull_requests = pull_requests_by_id(journals)
      locales = locales_by_user_id(journals)

      journals.each do |journal|
        notes = I18n.with_locale(locales[journal.user_id]) { convert(journal.notes, pull_requests) }
        journal.update_columns(notes:) if notes != journal.notes
      end
    end
  end

  def down
    # The converted comments stay, because the pull requests needed to restore the macros may be gone.
  end

  private

  def convert(notes, pull_requests)
    notes.gsub(MACRO) { |macro| comment(macro, pull_requests) }
  end

  def comment(macro, pull_requests)
    pull_request = pull_requests[macro_input(macro, "id")]
    params = pull_request && comment_params(pull_request, macro_input(macro, "state"))
    return macro if params.nil?

    I18n.t("repositories.github.pull_request_comment.#{params.delete(:state)}", **params)
  end

  # Macro inputs are JSON encoded HTML attributes, e.g. data-pull-request-state="&quot;merged&quot;"
  def macro_input(macro, name)
    value = macro[/\sdata-pull-request-#{name}="([^"]*)"/, 1]
    JSON.parse(CGI.unescapeHTML(value)) if value
  rescue JSON::ParserError
    nil
  end

  def comment_params(pull_request, state)
    return unless STATES.include?(state)

    actor = state == "merged" ? "merged_by" : "author"
    return if pull_request["#{actor}_login"].nil?

    {
      state:,
      pr_number: pull_request["number"],
      pr_title: pull_request["title"].to_s,
      pr_url: pull_request["github_html_url"],
      repository: pull_request["repository"],
      repository_url: pull_request["repository_html_url"] || pull_request["github_html_url"].sub(%r{/pull/\d+\z}, ""),
      actor.to_sym => pull_request["#{actor}_login"],
      "#{actor}_url": pull_request["#{actor}_url"]
    }
  end

  def pull_requests_by_id(journals)
    ids = journals.flat_map { |journal| journal.notes.scan(MACRO) }
                  .filter_map { |macro| macro_input(macro, "id") }
                  .grep(Integer)
                  .uniq
    return {} if ids.empty?

    select_all(<<~SQL.squish).index_by { |row| row["id"].to_i }
      SELECT github_pull_requests.id,
             github_pull_requests.number,
             github_pull_requests.title,
             github_pull_requests.github_html_url,
             github_pull_requests.repository,
             github_pull_requests.repository_html_url,
             authors.github_login AS author_login,
             authors.github_html_url AS author_url,
             mergers.github_login AS merged_by_login,
             mergers.github_html_url AS merged_by_url
      FROM github_pull_requests
      LEFT OUTER JOIN github_users authors ON authors.id = github_pull_requests.github_user_id
      LEFT OUTER JOIN github_users mergers ON mergers.id = github_pull_requests.merged_by_id
      WHERE github_pull_requests.id IN (#{ids.join(', ')})
    SQL
  end

  # Mirrors the locale of webhook requests: the language of the user who wrote the comment, otherwise
  # the default language, because GitHub sends no Accept-Language header.
  def locales_by_user_id(journals)
    available = I18n.available_locales.map(&:to_s)
    default = available.include?(Setting.default_language) ? Setting.default_language : I18n.default_locale

    select_rows("SELECT id, language FROM users WHERE id IN (#{journals.map(&:user_id).uniq.join(', ')})")
      .to_h { |id, language| [id.to_i, available.include?(language) ? language : default] }
      .tap { |locales| locales.default = default }
  end
end
