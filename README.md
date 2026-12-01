# Straddle Ruby SDK

This library provides convenient access to the Straddle API from Ruby.

The REST API documentation can be found on [docs.straddle.com](https://docs.straddle.com). The full API of this library can be found in [api.md](./api.md).

<br />

## Contents

- [Installation](#installation)
- [Usage](#usage)
- [API Reference](./api.md)
- [Environments and account scoping](#environments-and-account-scoping)
- [Authentication](#authentication)
- [File uploads](#file-uploads)
- [Enums](#enums)
- [Errors](#errors)
- [Client Options](#client-options)
- [Request Options](#request-options)
- [Retries and Timeouts](#retries-and-timeouts)
- [Webhooks](#webhooks)
- [Undocumented requests](#undocumented-requests)
- [Helpers](#helpers)
- [Requirements](#requirements)
- [Straddle documentation and support](#straddle-documentation-and-support)

<br />

## Installation

Add the gem to your application's `Gemfile`:

```ruby
gem "straddle", "~> 0.1.0" # x-release-please-version
```

Or install it directly:

```sh
gem install straddle
```

<br />

## Usage

```ruby
require "straddle"

client = Straddle::Client.new(
  bearer: ENV["BEARER"], # defaults to the BEARER env var
)

page = client.customers.list({ page_number: 1, page_size: 10 })

puts page.inspect
```

The examples in the following sections assume a `client` configured as shown above.

See the [API reference](./api.md) for every available operation.

<br />

## Environments and account scoping

Create an API key in the [Straddle Dashboard](https://dashboard.straddle.com) and match it to the selected environment. Sandbox uses `https://sandbox.straddle.com` (the default) and Production uses `https://production.straddle.com`. You can also override the base URL with `STRADDLE_BASE_URL`. See [environments](https://docs.straddle.com/api-reference/environments) and [API authentication](https://docs.straddle.com/api-reference/authentication).

For SaaS platform keys, pass the `Straddle-Account-Id` parameter to select the embedded account you are acting on. Direct accounts and marketplaces omit `Straddle-Account-Id` on customer, paykey, and Bridge calls and supply it only on seller-scoped operations such as charges and payouts. See [platform account scoping](https://docs.straddle.com/guides/embed/api-headers).

For write operations, pass an `Idempotency-Key` (10 to 40 printable ASCII characters) and reuse the same key when retrying a request. Never reuse an idempotency key after a `400` response. See [idempotency](https://docs.straddle.com/api-reference/idempotency).

<br />

## Authentication

Pass credentials to the generated client constructor. Environment variables are read automatically when supported by the target runtime.

| Option | Type | Default | Description |
| --- | --- | --- | --- |
| `bearer` | `String \| nil` | - | Send the API key as a bearer token in the `Authorization` header. Defaults to BEARER. |

Declared schemes:

- `Bearer` bearer token

<br />

## File uploads

A file parameter takes a `Pathname`, an open `IO` such as `File.open(path, "rb")`, a `StringIO`, or a `String` holding the contents. A `Pathname` or an opened file sends its base name as the part's file name. To set the file name or content type yourself, wrap the contents in `Straddle::FilePart.new(contents, filename: "name.txt", content_type: "text/plain")`.

```ruby
response = client.charges.upload_authorization_proof("7c9e6679-7425-40de-944b-e07fc1f90ae7", { file: "file" })

puts response.inspect
```

<br />

## Enums

Each enum is a module whose constants name its values, and whose `values` lists them. A string value reads back as a `Symbol`; integer, float and boolean values read back as themselves. For example, `Straddle::Models::Account::Type::BUSINESS` is `:business`, and `Straddle::Models::Account::Type.values` lists every value. Pass either the constant or the bare value. A value the module does not list is passed through as given rather than rejected, so a value the API adds later still reads back.

<br />

## Errors

Non-success responses throw generated API errors. Error objects expose status, headers, response body, and request metadata where the target runtime supports it.

```ruby
begin
  page = client.customers.list({ page_number: 1, page_size: 10 })

  puts page.inspect
rescue Straddle::Errors::APIError => error
  puts "#{error.status}: #{error.message}"
  puts error.request_id if error.request_id
  puts error.problem_details if error.problem_details
  raise
end
```

Documented error statuses: `400`, `401`, `403`, `404`, `422`, `500`.

<br />

## Client Options

Configure the generated client by setting any of these options when you create it.

```ruby
require "straddle"

client = Straddle::Client.new(
  timeout: 60.0,
  max_retries: 2,
)
```

| Option | Type | Default | Description |
| --- | --- | --- | --- |
| `bearer` | `String \| nil` | `ENV["BEARER"]` | Send the API key as a bearer token in the `Authorization` header. |
| `webhook_secret` | `String \| nil` | `ENV["STRADDLE_WEBHOOK_SECRET"]` | Secret used to verify incoming webhook signatures. |
| `base_url` | `String \| nil` | `ENV["STRADDLE_BASE_URL"]` | Override the default API base URL. |
| `max_retries` | `Integer` | `2` | Max number of retries to attempt after a failed retryable request. |
| `timeout` | `Float` | `60.0` | Seconds to wait for a response before timing out. |
| `initial_retry_delay` | `Float` | `0.5` | Base delay, in seconds, for retry backoff: the wait grows with the square of the retry count, so the first retry is sent right away. |
| `max_retry_delay` | `Float` | `8.0` | Upper bound, in seconds, on the delay between retries. |

<br />

## Request Options

| Option | Type | Default | Description |
| --- | --- | --- | --- |
| `idempotency_key` | `String` | - | Idempotency key for one request. This SDK configures no idempotency header, so it is not sent. |
| `extra_query` | `Hash` | - | Additional query parameters for one request. |
| `extra_headers` | `Hash` | - | Additional headers for one request. |
| `extra_body` | `Hash` | - | Additional body fields for one request. |
| `max_retries` | `Integer` | - | Override retry count for one request. |
| `timeout` | `Float` | - | Override timeout for one request. |

<br />

## Retries and Timeouts

Generated clients support request timeouts and retry temporary failures such as network errors, 408, 409, 429, and 5xx responses. Retry delays honor `Retry-After` headers when present. Tune the retry and timeout client options shown above, or override them per request.

<br />

## Webhooks

The webhook helper verifies the signature of each delivery your server receives, then decodes its body into a typed event. Pass it the request body exactly as it arrived, before any JSON parsing, together with the request headers: the signature covers the raw body, so one that was parsed and re-serialized fails verification. A delivery whose signature does not verify is rejected before it is decoded.

```ruby
# `payload` is the raw request body; `headers` holds the request headers.
event = client.webhooks.unwrap(payload, headers: headers)
```

The signing secret comes from the client's `webhook_secret` option, which defaults to the `STRADDLE_WEBHOOK_SECRET` environment variable. Pass `key:` to use a different secret for one call.

The same resource also has:

- `client.webhooks.verify_signature(payload: payload, headers: headers)` checks a delivery's signature, and fails when it does not verify.
- `client.webhooks.parse_unsafe(payload)` decodes a body into a typed event without checking its signature. Use it only for a body verified elsewhere, or in tests.

<br />

## Undocumented requests

Every generated method takes `request_options:` with `extra_query`, `extra_headers` and `extra_body`, which add query parameters, headers and body properties the document does not describe. For an endpoint the SDK has no method for, call `client.request` with the HTTP method and a path relative to the base URL, written without a leading `/`, which would resolve it from the host root instead:

```ruby
result = client.request(
  method: :post,
  path: "undocumented/endpoint",
  query: {"dry_run" => "true"},
  body: {name: "value"}
)

puts result.inspect
```

The request goes through the client’s authentication, retries and timeouts like any generated method, and the decoded JSON body comes back as plain hashes and arrays. The `rbi/` and `sig/` signatures do not describe this call, so in a file Sorbet or Steep checks, call it through `T.unsafe(client)` or an untyped binding.

<br />

## Helpers

- Every model is a `BaseModel`: pass a plain hash or a model instance, and read decoded values back as attributes.
- The gem ships `rbi/` and `sig/` trees, so Sorbet and Steep type-check calls into the SDK.

<br />

## Requirements

- Ruby >= 3.2

<br />

## Straddle documentation and support

- [API method reference](./api.md) for every generated method, parameter, and type.
- [Straddle guides](https://docs.straddle.com) for payment flows, sandbox testing, and API concepts.
- [API errors](https://docs.straddle.com/api-reference/errors) for status codes and recovery guidance.
- [Straddle Dashboard](https://dashboard.straddle.com) for API keys, webhooks, and sandbox testing.

Powered by Scalar.
