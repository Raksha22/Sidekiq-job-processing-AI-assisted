class ProcessingRequest < ApplicationRecord
  enum :status, {
    queued: 0,
    processing: 1,
    succeeded: 2,
    failed: 3,
    cancelled: 4,
    enqueue_failed: 5
  }

  validates :idempotency_key, presence: true, uniqueness: true
  validates :payload_checksum, :client_reference, :currency, presence: true
  validates :amount_cents, numericality: { greater_than: 0 }
  validates :currency, length: { is: 3 }

  scope :unfinished, -> { where(status: %i[queued processing]) }

  def payload_signature
    "#{client_reference}:#{amount_cents}:#{currency.upcase}"
  end
end
