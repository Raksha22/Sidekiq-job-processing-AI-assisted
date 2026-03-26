require "test_helper"

class ProcessingRequestsFlowTest < ActionDispatch::IntegrationTest
  include ActiveJob::TestHelper

  setup do
    ActiveJob::Base.queue_adapter = :test
    ProcessingRequest.delete_all
  end

  test "create request returns 201 and enqueues job" do
    assert_enqueued_jobs 1, only: ProcessProcessingRequestJob do
      post "/api/v1/processing_requests",
           params: {
             request: {
               client_reference: "order-1",
               amount_cents: 1500,
               currency: "usd"
             }
           },
           headers: { "Idempotency-Key" => "idem-001" }
    end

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
