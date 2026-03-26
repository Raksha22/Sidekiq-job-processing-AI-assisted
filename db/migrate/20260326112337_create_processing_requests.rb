class CreateProcessingRequests < ActiveRecord::Migration[7.2]
  def change
    create_table :processing_requests do |t|
      t.string :idempotency_key, null: false
      t.string :payload_checksum, null: false
      t.string :client_reference, null: false
      t.integer :amount_cents, null: false
      t.string :currency, null: false
      t.integer :status, null: false, default: 0
      t.integer :attempt_count, null: false, default: 0
      t.string :downstream_reference
      t.text :last_error
      t.datetime :started_at
      t.datetime :finished_at
      t.datetime :cancel_requested_at
      t.integer :lock_version, null: false, default: 0
      t.timestamps
    end
    add_index :processing_requests, :idempotency_key, unique: true
    add_index :processing_requests, :status
    add_index :processing_requests, :client_reference
    add_index :processing_requests, :downstream_reference, unique: true
    add_check_constraint :processing_requests, "amount_cents > 0", name: "amount_cents_positive"
  end
end
