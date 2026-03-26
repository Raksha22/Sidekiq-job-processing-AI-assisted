require "test_helper"

class ProcessingRequestsFlowTest < ActionDispatch::IntegrationTest
  setup do
    ProcessingRequest.delete_all
  end

  test "create request returns 201" do
    post "/api/v1/processing_requests",
      params: {
        request: {
          client_reference: "order-1",
          amount_cents: 1500,
          currency: "usd"
        }
      },
      headers: { "Idempotency-Key" => "idem-001" }

    assert_response :created
    body = response.parsed_body
    assert_equal "queued", body["status"]
  end

  test "duplicate with same payload returns 202 while unfinished" do
    post "/api/v1/processing_requests",
         params: {
           request: {
             client_reference: "order-2",
             amount_cents: 1500,
             currency: "usd"
           }
         },
         headers: { "Idempotency-Key" => "idem-duplicate-1" }

    assert_response :created

    post "/api/v1/processing_requests",
         params: {
           request: {
             client_reference: "order-2",
             amount_cents: 1500,
             currency: "usd"
           }
         },
         headers: { "Idempotency-Key" => "idem-duplicate-1" }

    assert_response :accepted
  end

  test "duplicate with different payload returns 409" do
    post "/api/v1/processing_requests",
         params: {
           request: {
             client_reference: "order-3",
             amount_cents: 1500,
             currency: "usd"
           }
         },
         headers: { "Idempotency-Key" => "idem-duplicate-2" }

    assert_response :created

    post "/api/v1/processing_requests",
         params: {
           request: {
             client_reference: "order-3",
             amount_cents: 2000,
             currency: "usd"
           }
         },
         headers: { "Idempotency-Key" => "idem-duplicate-2" }

    assert_response :conflict
  end

  test "missing idempotency key returns 400" do
    post "/api/v1/processing_requests",
         params: {
           request: {
             client_reference: "order-4",
             amount_cents: 1500,
             currency: "usd"
           }
         }

    assert_response :bad_request
  end

  test "returns 503 when queue is unavailable" do
    original_perform_async = ProcessProcessingRequestWorker.method(:perform_async)
    ProcessProcessingRequestWorker.define_singleton_method(:perform_async) { |_id| raise Errno::ECONNREFUSED }

    begin
      assert_no_difference -> { ProcessingRequest.count } do
        post "/api/v1/processing_requests",
          params: {
            request: {
              client_reference: "order-unavailable-1",
              amount_cents: 1500,
              currency: "usd"
            }
          },
          headers: { "Idempotency-Key" => "idem-queue-down-1" }
      end
    ensure
      ProcessProcessingRequestWorker.define_singleton_method(:perform_async, original_perform_async)
    end

    assert_response :service_unavailable
    assert_nil ProcessingRequest.find_by(idempotency_key: "idem-queue-down-1")
  end

  test "controlled retry re-enqueues enqueue_failed request" do
    record = ProcessingRequest.create!(
      idempotency_key: "idem-retry-1",
      payload_checksum: "x",
      client_reference: "order-r1",
      amount_cents: 1500,
      currency: "USD",
      status: :enqueue_failed,
      last_error: "queue unavailable before enqueue",
      finished_at: Time.current
    )

    original_perform_async = ProcessProcessingRequestWorker.method(:perform_async)
    called = false
    ProcessProcessingRequestWorker.define_singleton_method(:perform_async) do |_id|
      called = true
    end

    begin
      post "/api/v1/processing_requests/#{record.id}/retry_enqueue"
    ensure
      ProcessProcessingRequestWorker.define_singleton_method(:perform_async, original_perform_async)
    end

    assert_response :accepted
    assert called
    assert_equal "queued", record.reload.status
    assert_nil record.last_error
  end

  test "controlled retry returns 409 for non enqueue_failed request" do
    record = ProcessingRequest.create!(
      idempotency_key: "idem-retry-2",
      payload_checksum: "x",
      client_reference: "order-r2",
      amount_cents: 1500,
      currency: "USD",
      status: :queued
    )

    post "/api/v1/processing_requests/#{record.id}/retry_enqueue"

    assert_response :conflict
  end

  test "cancel active request returns 200 and marks cancelled" do
    post "/api/v1/processing_requests",
         params: {
           request: {
             client_reference: "order-5",
             amount_cents: 1500,
             currency: "usd"
           }
         },
         headers: { "Idempotency-Key" => "idem-cancel-1" }

    id = response.parsed_body["id"]
    post "/api/v1/processing_requests/#{id}/cancel"

    assert_response :ok
    assert_equal "cancelled", ProcessingRequest.find(id).status
  end
end
