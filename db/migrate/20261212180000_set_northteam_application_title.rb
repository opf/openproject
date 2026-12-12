# frozen_string_literal: true

#-- copyright
# NorthTeam branding modification to the OpenProject codebase.
# Original OpenProject copyright and GPL-3.0 notices remain in the
# upstream source files, COPYRIGHT and LICENSE.
#++

class SetNorthTeamApplicationTitle < ActiveRecord::Migration[8.1]
  def up
    return unless Setting.exists?(:app_title)

    # Preserve a deliberately customized instance title. Replace only the
    # upstream default so existing deployments adopt the NorthTeam identity.
    Setting[:app_title] = "NorthTeam" if Setting[:app_title].to_s == "OpenProject"
  end

  def down
    return unless Setting.exists?(:app_title)

    Setting[:app_title] = "OpenProject" if Setting[:app_title].to_s == "NorthTeam"
  end
end
