require "test_helper"

class ProcessProcessingRequestWorkerTest < ActiveSupport::TestCase
  setup do
    ProcessingRequest.delete_all
  end

  test "marks permanent failures as failed and does not keep queued" do
    request = ProcessingRequest.create!(
      idempotency_key: "idem-permanent-1",
      payload_checksum: "x",
      client_reference: "order-6",
      amount_cents: 50_000_000,
      currency: "USD",
      status: :queued
    )

    ProcessProcessingRequestWorker.new.perform(request.id)

    request.reload
    assert_equal "failed", request.status
    assert_includes request.last_error, "bad amount"
  end

  test "marks failed when retries are exhausted" do
    request = ProcessingRequest.create!(
      idempotency_key: "idem-exhausted-1",
      payload_checksum: "x",
      client_reference: "order-7",
      amount_cents: 1500,
      currency: "USD",
      status: :queued
    )

    payload = { "args" => [ request.id ] }
    exception = DownstreamProcessor::TemporaryFailure.new("downstream timeout")

    ProcessProcessingRequestWorker.sidekiq_retries_exhausted_block.call(payload, exception)

    request.reload
    assert_equal "failed", request.status
    assert_includes request.last_error, "retries exhausted"
    assert_not_nil request.finished_at
  end
end
