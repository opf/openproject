# frozen_string_literal: true

class AddIndexGoodJobsDiscardedJobClass < ActiveRecord::Migration[8.1]
  disable_ddl_transaction!

  def change
    add_index :good_jobs, %i[job_class finished_at],
              name: :index_good_jobs_on_discarded_job_class,
              where: "finished_at IS NOT NULL AND error IS NOT NULL",
              algorithm: :concurrently,
              if_not_exists: true
  end
end
