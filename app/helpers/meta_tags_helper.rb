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

module MetaTagsHelper
  ##
  # Use meta-tags to output title and site name
  def output_title_and_meta_tags
    display_meta_tags title: page_title(*html_title_parts)
  end

  def page_title(*parts)
    app_title = Setting.app_title.presence || "NorthTeam"
    app_title = "NorthTeam" if app_title == "OpenProject"
    (parts.reverse + [app_title]).join(" | ")
  end

  # Unescaped counterpart of +html_title_parts+ for callers that assemble a title outside
  # of a page render, where neither @html_title nor @project is set.
  def page_title_with_project(*parts, project: nil)
    page_title(*[project&.name, *parts].compact_blank.map(&:to_s))
  end

  def initializer_meta_tag
    tag :meta,
        name: :openproject_initializer,
        data: {
          locale: I18n.locale,
          defaultLocale: I18n.default_locale,
          instanceLocale: Setting.default_language,
          firstWeekOfYear: locale_first_week_of_year,
          firstDayOfWeek: locale_first_day_of_week,
          environment: Rails.env,
          edition: OpenProject::Configuration.edition,
          "asset-host": OpenProject::Configuration.rails_asset_host.presence
        }.compact
  end

  # Emits a <link rel="canonical"> pointing to the URL built from each record's
  # current display identifier (the work package's display_id and the project's
  # identifier), so search engines always see the most recent identifier even
  # when the page was reached via an older alias.
  def canonical_link_tag(work_package: nil, project: nil)
    canonical_path =
      if work_package && controller_name == "work_packages" && request.path_parameters[:id].present?
        work_package_canonical_path(work_package)
      elsif project && request.path.match?(%r{/projects/[^/]+})
        project_canonical_path(project)
      end

    tag.link rel: :canonical, href: "#{request.base_url}#{canonical_path}" if canonical_path
  end

  ##
  # Writer of html_title as string
  def html_title(*args)
    raise "Don't use html_title getter" if args.empty?

    @html_title ||= []
    @html_title += args
  end

  ##
  # The html title parts currently defined
  def html_title_parts
    [].tap do |parts|
      parts << h(@project.name) if @project
      parts.concat @html_title.map(&:to_s) if @html_title
    end
  end

  private

  def work_package_canonical_path(work_package)
    request.path
      .sub("/projects/#{request.path_parameters[:project_id]}", "/projects/#{work_package.project.identifier}")
      .sub("/work_packages/#{request.path_parameters[:id]}", "/work_packages/#{work_package.display_id}")
  end

  def project_canonical_path(project)
    request.path.sub(%r{/projects/[^/]+}, "/projects/#{project.identifier}")
  end
end
