# README

1. **Duplicate request handling**: existing idempotency key returns `202` or `200`.
2. **Retry logic without duplication**: retries on temporary failures only; no new request row.
3. **Downstream failure handling**: temporary vs permanent vs corruption paths.
4. **Concurrency/race conditions**: unique index + `RecordNotUnique` recovery + row locks.
5. **Cancellation handling**: cancel endpoint + pre/post processing cancellation checks.

### Technical expectations

1. **Idempotency mechanism**: header key + payload checksum.
2. **DB constraints**: unique indexes + check constraint.
3. **Logging**: structured event logs in controller/job.
4. **Performance checks**: job duration captured in milliseconds.
5. **Error handling**: explicit 400/409/500 handling plus retry/discard strategy.

### API response expectations

- `200/201` success: returned by existing/synchronous states and create.
- `202 Accepted`: duplicate while still in progress.
- `400 Bad Request`: invalid/missing input or missing id.
- `409 Conflict`: key reuse mismatch or cancel finalized request.
- `500 Internal Server Error`: guarded unexpected exceptions.

### Edge cases

1. **Duplicate requests**: handled.
2. **Retry duplication**: handled via idempotent row and retry strategy.
3. **Downstream failure**: handled via retry/discard.
4. **User cancellation**: handled.
5. **Concurrent updates**: handled via DB lock + unique index.
6. **Slow processing**: simulated latency and async `202/201` flow.
7. **Data corruption**: explicit corruption exception path.
8. **When NOT to retry**: permanent failures and corruption use `discard_on`.

## Local setup

```bash
bundle install
bin/rails db:create db:migrate
bin/rails s
```

Run tests:

```bash
bin/rails test
```
