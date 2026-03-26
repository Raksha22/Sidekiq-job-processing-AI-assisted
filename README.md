# AI-Assisted Build (Rails Assignment)

This project implements a production-style backend processing service in Ruby on Rails with idempotency, retries, failure handling, and concurrency safety.

## What this service does

- Accepts processing requests over API.
- Stores request state in PostgreSQL.
- Processes requests asynchronously with Sidekiq.
- Prevents duplicate processing with idempotency keys.
- Handles transient and permanent downstream failures safely.
- Supports cancellation and controlled re-enqueue flow.

## Tech stack

- Ruby on Rails API (`rails 7.2`)
- PostgreSQL
- Sidekiq + Redis
- Sidekiq Cron (scheduled maintenance)

## Data model (`processing_requests`)

Important fields:
- `idempotency_key` (unique)
- `payload_checksum` (detect key reuse with changed payload)
- `status` enum: `queued`, `processing`, `succeeded`, `failed`, `cancelled`, `enqueue_failed`
- `attempt_count`
- `downstream_reference` (unique)
- `last_error`, `started_at`, `finished_at`, `cancel_requested_at`
- `lock_version` (optimistic locking)

DB protections:
- unique index on `idempotency_key`
- unique index on `downstream_reference`
- check constraint `amount_cents > 0`

## API endpoints

### Create request

- `POST /api/v1/processing_requests`
- Required header: `Idempotency-Key`

Response codes:
- `201 Created` - new request persisted and enqueued
- `202 Accepted` - duplicate with same payload and not yet terminal
- `200 OK` - duplicate with same payload and terminal
- `400 Bad Request` - missing/invalid parameters or missing idempotency key
- `409 Conflict` - same idempotency key used with different payload
- `503 Service Unavailable` - queue unavailable
- `500 Internal Server Error` - unexpected server issue

### Show request

- `GET /api/v1/processing_requests/:id`
- `200` on success, `400` if not found/invalid id

### Cancel request

- `POST /api/v1/processing_requests/:id/cancel`
- `200` if cancelled, `409` if already terminal, `400` for invalid id

### Controlled retry enqueue

- `POST /api/v1/processing_requests/:id/retry_enqueue`
- Allowed only when status is `enqueue_failed`
- `202` when re-enqueued, `409` if not eligible, `503` if queue unavailable

## Background processing behavior

Worker: `ProcessProcessingRequestWorker`

- Uses Sidekiq retries (`retry: 4`)
- Retry backoff is exponential with jitter to avoid retry spikes
- Temporary downstream failures are retried
- Permanent/data-corruption failures are marked `failed` and not retried
- Retries exhausted hook marks record `failed` with terminal error

## Concurrency and idempotency strategy

- Idempotency enforced by `Idempotency-Key` + checksum comparison
- DB uniqueness guarantees no duplicate key rows
- `with_lock` used on critical state transitions
- `lock_version` protects against stale updates in concurrent writes
- Race on duplicate create handled via `RecordNotUnique` recovery lookup

## Scheduled maintenance

Scheduled via Sidekiq Cron:
- Every 5 minutes: `enqueue_queued` backlog in batches
- Every 15 minutes: `cleanup_stale` queued records

Manual tasks are also available:
- `bundle exec rake processing_requests:cleanup_stale`
- `bundle exec rake processing_requests:enqueue_queued`

## Local setup

```bash
bundle install
bin/rails db:create db:migrate
```

Run services (separate terminals):

```bash
redis-server
bundle exec sidekiq
bin/rails s
```

Run tests:

```bash
bin/rails test
```

Sidekiq Web UI:
- `http://localhost:3000/sidekiq`

## Postman

Collection file:
- `docs/postman_collection.json`

Import into Postman and set variables:
- `base_url = http://localhost:3000`
- `idempotency_key = any fresh value`
- `processing_request_id = set from create/show response`

Suggested run order:
1. `Create request (201)`
2. `Duplicate same payload (202 or 200)`
3. `Duplicate different payload (409)`
4. `Get request status (200)`
5. `Cancel request (200 or 409)`
6. `Create while Redis down (503 demo)`
7. `Controlled retry enqueue_failed (202 or 409 or 503)`
8. `Create missing idempotency key (400)`

## Requirement coverage map

- REST API endpoint: implemented
- Background job (Sidekiq): implemented
- Persist data with status: implemented
- Duplicate handling and idempotency: implemented
- Retry logic without duplication: implemented
- Downstream failure + no-retry cases: implemented
- Concurrency/race and cancellation handling: implemented
- DB constraints, logging, performance timing, error handling: implemented
- Optional tests and Postman collection: implemented
