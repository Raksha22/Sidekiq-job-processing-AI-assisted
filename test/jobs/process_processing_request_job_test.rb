require "test_helper"

class ProcessProcessingRequestJobTest < ActiveJob::TestCase
  test "marks permanent failures as failed and does not retry" do
    request = ProcessingRequest.create!(
      idempotency_key: "idem-permanent-1",
      payload_checksum: "x",
      client_reference: "order-6",
      amount_cents: 50_000_000,
      currency: "USD",
      status: :queued
    )

    ProcessProcessingRequestJob.perform_now(request.id)

    request.reload
    assert_equal "failed", request.status
    assert_includes request.last_error, "bad amount"
  end
end
