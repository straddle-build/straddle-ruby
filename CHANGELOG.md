# Changelog

## [1.1.1](https://github.com/straddle-build/straddle-ruby/compare/v1.1.0...v1.1.1) (2026-12-01)


### Chores

* **api:** update generated SDK content ([912cd42](https://github.com/straddle-build/straddle-ruby/commit/912cd42db2ec66ca60da17e1cec592d6034bffda))


### Documentation

* hand README.md ownership to Scalar readme.sections config ([f3a82d6](https://github.com/straddle-build/straddle-ruby/commit/f3a82d6d0f4b415882ec63a1dfe7c87e5f180732))

## [1.1.0](https://github.com/straddle-build/straddle-ruby/compare/v1.0.4...v1.1.0) (2026-12-01)


### Features

* **api:** add types-classes `(top-level):WebhookParsedParams` ([d37998b](https://github.com/straddle-build/straddle-ruby/commit/d37998b82801525fea56f3c478ba41b19ac5b1e3))


### Bug Fixes

* **Client:** [EG-1003] send a valid User-Agent ([f49a1cf](https://github.com/straddle-build/straddle-ruby/commit/f49a1cf57846c7305b22b821667356de6e1d3450))
* **Client:** [EG-1003] send a valid User-Agent ([9c3d427](https://github.com/straddle-build/straddle-ruby/commit/9c3d427524917bfce8e05d4c58f32c9468f74d23))


### Chores

* temporarily align conflicting files for Scalar 0.47.0 / API 1.0.6 regeneration ([4c4f3bc](https://github.com/straddle-build/straddle-ruby/commit/4c4f3bc705e0e6dc67afc89693f923d4f73480f0))


### Documentation

* refresh Ruby SDK quickstart and examples ([#4](https://github.com/straddle-build/straddle-ruby/issues/4)) ([ea6875a](https://github.com/straddle-build/straddle-ruby/commit/ea6875a7413774b108ad2d092d740b95a8e142d8))
* restore Ruby README quickstart after 1.0.6 sync ([5e6629b](https://github.com/straddle-build/straddle-ruby/commit/5e6629bbd99e8bb5523c4ac737a15742c0949bdf))

## [1.0.4](https://github.com/straddle-build/straddle-ruby/compare/v1.0.0...v1.0.4) (2026-09-13)


### ⚠ BREAKING CHANGES

* **api:** 16 breaking changes to the SDK surface.
    - Response content type of `bridge.createBankAccountPaykey` changed from `text/plain` to `application/json`.
    - `400` error response of `bridge.createBankAccountPaykey` changed from `error_response` to `error_response`.
    - Response content type of `customers.create` changed from `text/plain` to `application/json`.
    - `400` error response of `customers.create` changed from `error_response` to `error_response`.
    - Response content type of `charges.create` changed from `text/plain` to `application/json`.
    - `400` error response of `charges.create` changed from `error_response` to `error_response`.
    - Response content type of `payouts.create` changed from `text/plain` to `application/json`.
    - `400` error response of `payouts.create` changed from `error_response` to `error_response`.
    - Property `payout.created_at` is now required.
    - Property `payout.created_at` type changed from `string<date-time> | null` to `string<date-time>`.
    - Property `payout.updated_at` is now required.
    - Property `payout.updated_at` type changed from `string<date-time> | null` to `string<date-time>`.
    - Property `unmasked_payout.created_at` is now required.
    - Property `unmasked_payout.created_at` type changed from `string<date-time> | null` to `string<date-time>`.
    - Property `unmasked_payout.updated_at` is now required.
    - Property `unmasked_payout.updated_at` type changed from `string<date-time> | null` to `string<date-time>`.
* **api:** 4 breaking changes to the SDK surface.
    - Property `embed_error_response.data` type changed from `unknown | null` to `unknown`.
    - Schema `customer_address` shape changed.
    - Schema `unmasked_compliance_profile` shape changed.
    - Schema `compliance_profile` shape changed.

### Features

* **api:** update property embed_error_response.data (+3 more changes) ([5831731](https://github.com/straddle-build/straddle-ruby/commit/58317314c523b64a34c612b42865ca6f1a280273))
* **api:** update SDK surface (17 changes) ([240b1ad](https://github.com/straddle-build/straddle-ruby/commit/240b1adb0d63f7970583a176f74edfd59ac32b9c))


### Chores

* release 1.0.3 ([b66c899](https://github.com/straddle-build/straddle-ruby/commit/b66c899c3526406bc2c2aac0971005414c93e1f4))
* release 1.0.3 ([79f8e16](https://github.com/straddle-build/straddle-ruby/commit/79f8e164d9230f65874ac8b2c270899f76a0e184))
* release 1.0.4 ([da97155](https://github.com/straddle-build/straddle-ruby/commit/da97155f00da180a14f6f2ac3d73434a477c0a31))
* release 1.0.4 ([541ab1e](https://github.com/straddle-build/straddle-ruby/commit/541ab1ee99434518fc7ba6d303a7398c44d52dd6))

## [1.0.0](https://github.com/straddle-build/straddle-ruby/compare/v0.1.0...v1.0.0) (2026-09-02)


### Features

* **api:** initial SDK generation ([3b9b199](https://github.com/straddle-build/straddle-ruby/commit/3b9b199fb126e76887389793ecf4ce30e5bb7ad1))


### Chores

* **api:** update generated SDK content ([de59388](https://github.com/straddle-build/straddle-ruby/commit/de59388002ac56f2cad30e0759b8f20a67b6eeee))
* release 1.0.0 ([43a7af7](https://github.com/straddle-build/straddle-ruby/commit/43a7af767aaa4c8bd9d248500dad748a0be6874b))
* release 1.0.0 ([3a93097](https://github.com/straddle-build/straddle-ruby/commit/3a93097e772603de73131d75144df1f3349da315))
