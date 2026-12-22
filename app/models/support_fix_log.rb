# == Schema Information
#
# Table name: support_fix_logs
#
#  id                 :bigint           not null, primary key
#  after              :jsonb            not null
#  before             :jsonb            not null
#  finding_code       :string
#  fix_key            :string           not null
#  params             :jsonb            not null
#  source             :string           default("panel"), not null
#  undone_at          :datetime
#  created_at         :datetime         not null
#  updated_at         :datetime         not null
#  account_id         :bigint           not null
#  support_session_id :bigint
#  user_id            :bigint
#
# Indexes
#
#  index_support_fix_logs_on_account_id_and_created_at  (account_id,created_at)
#  index_support_fix_logs_on_support_session_id         (support_session_id)
#
class SupportFixLog < ApplicationRecord
  belongs_to :account
  belongs_to :user, optional: true
  belongs_to :support_session, optional: true

  validates :fix_key, presence: true
end
