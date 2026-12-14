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

class Version < ApplicationRecord
  include ::Versions::ProjectSharing
  include ::Scopes::Scoped

  belongs_to :project
  has_many :work_package_versions, dependent: :delete_all
  has_many :targeted_work_packages,
           -> { where(work_package_versions: { kind: "target" }) },
           through: :work_package_versions, source: :work_package
  has_many :observed_in_work_packages,
           -> { where(work_package_versions: { kind: "observed_in" }) },
           through: :work_package_versions, source: :work_package
  acts_as_customizable

  VERSION_STATUSES = %w(open locked closed).freeze
  VERSION_SHARINGS = %w(none descendants hierarchy tree system).freeze

  validates :name,
            presence: true,
            uniqueness: { scope: [:project_id], case_sensitive: false }

  validates :effective_date, format: { with: /\A\d{4}-\d{2}-\d{2}\z/, message: :not_a_date, allow_nil: true }
  validates :start_date, format: { with: /\A\d{4}-\d{2}-\d{2}\z/, message: :not_a_date, allow_nil: true }
  validates :status, inclusion: { in: VERSION_STATUSES }
  validate :validate_start_date_before_effective_date

  scopes :rolled_up,
         :shared_with

  # Returns versions that are either:
  # - from projects the user can see (via :view_work_packages)
  # - systemwide versions
  # - or referenced by a work package visible to the user (e.g., via sharing)
  scope :visible, ->(*args) {
    user = args.first || User.current
    joins(:project)
      .merge(Project.allowed_to(user, :view_work_packages))
      .or(Project.allowed_to(user, :manage_versions))
      .or(Version.systemwide)
      .or(Version.shared_via_work_packages(user))
  }

  scope :systemwide, -> { where(sharing: "system") }

  scope :shared_via_work_packages, ->(*args) {
    user = args.first || User.current
    where(id: WorkPackageVersion.where(kind: "target")
                                .where(work_package_id: WorkPackage.visible(user).select(:id))
                                .select(:version_id))
  }

  def self.with_status_open
    where(status: "open")
  end

  # Orders versions by status (open -> locked -> closed) and then by effective_date DESC.
  # Within each status group: latest effective_date first, NULL dates last.
  scope :ordered_by_status_and_date, -> {
    order(
      Arel.sql(<<~SQL.squish)
        CASE status
          WHEN 'open' THEN 0
          WHEN 'locked' THEN 1
          WHEN 'closed' THEN 2
          ELSE 3
        END,
        effective_date DESC NULLS LAST
      SQL
    )
  }

  # Returns true if +user+ or current user is allowed to view the version
  def visible?(user = User.current)
    systemwide? ||
      user.allowed_in_project?(:view_work_packages, project) ||
      user.allowed_in_project?(:manage_versions, project) ||
      targeted_work_packages.visible(user).exists?
  end

  def due_date
    effective_date
  end

  # Returns the total estimated time for this version
  # (sum of leaves estimated_hours)
  def estimated_hours
    @estimated_hours ||= targeted_work_packages.leaves.sum(:estimated_hours).to_f
  end

  # Returns the total reported time for this version
  def spent_hours
    @spent_hours ||= TimeEntry
      .not_ongoing
      .where(entity_type: "WorkPackage", entity_id: targeted_work_packages.select(:id))
      .sum(:hours)
      .to_f
  end

  def closed?
    status == "closed"
  end

  def open?
    status == "open"
  end

  # Returns true if the version is completed: finish date reached and no open issues
  def completed?
    effective_date && (effective_date <= Date.today) && open_issues_count.zero?
  end

  def systemwide?
    sharing == "system"
  end

  # Returns the completion percentage of this version based on the amount of open/closed issues
  # and the time spent on the open issues.
  def completed_percent
    if issues_count.zero?
      0
    elsif open_issues_count.zero?
      100
    else
      issues_progress(false) + issues_progress(true)
    end
  end

  # Returns the percentage of issues that have been marked as 'closed'.
  def closed_percent
    if issues_count.zero?
      0
    else
      issues_progress(false)
    end
  end

  # Returns true if the version is overdue: finish date reached and some open issues
  def overdue?
    effective_date && (effective_date < Date.today) && (open_issues_count > 0)
  end

  # Returns assigned issues count
  def issues_count
    @issues_count ||= targeted_work_packages.count
  end

  # Returns the total amount of open issues for this version.
  def open_issues_count
    @open_issues_count ||= targeted_work_packages.merge(WorkPackage.with_status_open).size
  end

  # Returns the total amount of closed issues for this version.
  def closed_issues_count
    @closed_issues_count ||= targeted_work_packages.merge(WorkPackage.with_status_closed).size
  end

  # Returns the total amount of to-do issues for this version.
  def to_do_issues_count
    @to_do_issues_count ||= targeted_work_packages.merge(WorkPackage.with_status_to_do).size
  end

  # Returns the total amount of in progress issues for this version.
  def in_progress_issues_count
    @in_progress_issues_count ||= targeted_work_packages.merge(WorkPackage.with_status_in_progress).size
  end

  def to_do_issues_count_percent
    issues_count_percent(to_do_issues_count)
  end

  def in_progress_issues_count_percent
    issues_count_percent(in_progress_issues_count)
  end

  def closed_issues_count_percent
    issues_count_percent(closed_issues_count)
  end

  def wiki_page
    if project.wiki && wiki_page_title.present?
      @wiki_page ||= project.wiki.find_page(wiki_page_title)
    end
    @wiki_page
  end

  def to_s
    name
  end

  def to_s_with_project
    "#{project} - #{name}"
  end

  def to_s_for_project(other_project)
    if other_project == project
      name
    else
      to_s_with_project
    end
  end

  # Versions are sorted by "Project Name - Version name"
  def <=>(other)
    # using string interpolation for comparison is not efficient
    # (see to_s_with_project's implementation) but I wanted to
    # tie the comparison to the presentation as sorting is mostly
    # used within sorted tables.
    # Thus, when the representation changes, the sorting will change as well.
    to_s_with_project.downcase <=> other.to_s_with_project.downcase
  end

  private

  def validate_start_date_before_effective_date
    if effective_date && start_date && effective_date < start_date
      errors.add :effective_date, :greater_than_start_date
    end
  end

  # Returns the average estimated time of assigned issues
  # or 1 if no issue has an estimated time
  # Used to weight unestimated issues in progress calculation
  def estimated_average
    if @estimated_average.nil?
      average = targeted_work_packages.average(:estimated_hours).to_f
      if average.zero?
        average = 1
      end
      @estimated_average = average
    end
    @estimated_average
  end

  def issues_count_percent(count)
    return 0 if issues_count.zero?

    count.to_f / issues_count * 100
  end

  # Returns the total progress of open or closed issues.  The returned percentage takes into account
  # the amount of estimated time set for this version.
  #
  # Examples:
  # issues_progress(true)   => returns the progress percentage for open issues.
  # issues_progress(false)  => returns the progress percentage for closed issues.
  def issues_progress(open) # rubocop:disable Metrics/AbcSize
    @issues_progress ||= {}
    @issues_progress[open] ||= begin
      progress = 0

      if issues_count > 0
        ratio = open ? "done_ratio" : 100
        sum_sql = OpenProject::SqlSanitization.sanitize(
          "COALESCE(#{WorkPackage.table_name}.estimated_hours, ?) * #{ratio}", estimated_average
        )

        done = targeted_work_packages
          .joins(:status).merge(open ? Status.not_closed : Status.closed)
          .sum(sum_sql)
        progress = done.to_f / (estimated_average * issues_count)
      end
      progress
    end
  end
end
