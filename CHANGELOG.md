# Changelog

All notable changes to sso_openid are documented here, one entry per release. Entry format
follows `specs/001-release-security-fix/contracts/release-changelog-entry.md`.

## [v7.5.0.beta.1] - 2026-12-05

### Security
- NFG-5578: stop depending on the whole `rails` gem. The gemspec now requires only `railties`,
  `actionpack`, `actionview` and `activesupport` (`~> 7.2`), so `activestorage` (7 CVEs) and
  `actionmailer`/`actioncable`/`activejob` are no longer pulled in by this gem. Host apps that use
  `rails` keep their own copies.
- NFG-5578: raise the `nokogiri` floor to `>= 1.19.5` and pin patched `net-imap` (>= 0.5.15),
  `concurrent-ruby` (>= 1.3.7), `crass` (>= 1.0.8), `mail` (>= 2.9.1), `json` (>= 2.19.9),
  `uri` (>= 1.0.4), `rack` (>= 2.2.26), `addressable` (>= 2.9.1) and `websocket-driver` (>= 0.9.1).
- Not fixable on Rails 7.2: advisories in `activesupport`, `actionpack` and `actionview` are fixed
  only in Rails 8.0.5.2+/8.1.4.1+, and `rack-protection` 4.2.2 needs rack 3.

### Changed
- NFG-5579: the sign-in landing page (`SessionsController#new`) auto-submits again, but only when
  `Sec-Fetch-Site` is `same-origin`, `same-site` or `none`. A `cross-site` or missing header still
  requires the click added in NFG-4930. `same-site` includes sibling subdomains of the registered
  domain. The response sends `Vary: Sec-Fetch-Site`.
- Dummy test app loads only the ActiveRecord, ActionController and ActionView railties, and
  `spec/rails_helper.rb` now defaults `RAILS_ENV` to `test` (the full suite previously ran in
  development and failed one spec).

## [v7.4.0] - 2026-11-03

### Security
- NFG-3714: upgrade `omniauth` 1.9.2 to 2.x, which fixes CVE-2015-9284 (login CSRF: a third-party
  page could start the OmniAuth request phase for a victim). omniauth 2 only runs the request phase
  on a POST, and the new `omniauth-rails_csrf_protection` dependency verifies the Rails authenticity
  token on that POST. `omniauth_openid_connect` moves 0.3.5 to 0.6.1 to allow omniauth 2
  (`openid_connect` stays on 1.x).

### Changed
- A GET to the auth path (`/admin/auth/sso-openid`) no longer redirects straight to Auth0. It now
  renders a standalone page (`SessionsController#new`) with a "Continue to sign in" button that POSTs
  to the same path with an authenticity token (it does not auto-submit, so a cross-site page cannot
  start the request phase without a click, NFG-4930); the strategy then redirects to Auth0 as before. Every existing GET
  entry point in host apps (`/login`, `/sidekiq_web` redirects, emailed login URLs, cross-app links,
  `authenticate_admin!`) keeps working without changes. Query params such as `login_hint`,
  `activated` and `pwdReset` are carried over.
- A POST without a valid token fails the request phase and lands on `/auth/failure`, i.e. the host
  app's `sso_openid_failure_path`.

### Host app requirements
- `protect_from_forgery` must be active on `ApplicationController` (the Rails default); the token on
  the form on that page is a regular Rails per-form CSRF token.
- omniauth 2.3 logs a warning on each request phase when it builds URLs from the request host.
  Silence it in the host app with `OmniAuth.config.allowed_hosts = [...]` or
  `OmniAuth.config.full_host`.

## [v7.3.4] - 2026-10-26

### Security
- NFG-4485: opt-in `SsoOpenid.configuration.max_auth_age` (seconds or an ActiveSupport::Duration).
  When set, `/authorize` is sent `max_age`, and the callback rejects an ID token whose `auth_time`
  is missing or older than `max_auth_age` (plus 60s of clock-skew leeway), sending the user through
  Auth0 logout back to the login screen so credentials are required. Default `nil`: no behavior
  change for apps that do not set it. See
  https://auth0.com/docs/authenticate/login/max-age-reauthentication

### Changed
- `SpecHelpers#sso_openid_omniauth_stub_for` now mints an unsigned JWT `id_token` carrying
  `auth_time` (new optional `auth_time:` keyword, default now) instead of the literal string
  `'asdf1234'`, so host apps that enable `max_auth_age` can still sign in under test.

## [v7.3.2] - 2026-08-26

### Security
- Includes the Rails 7.2.3.1 upgrade and dependency remediation merged for NFG-3645 (see that
  ticket for the full CVE list this was intended to address).
- **Verification status: not scanned.** A fresh dependency-vulnerability scan against this exact
  tag has **not** been run (no Snyk access was available at release time). This means neither
  "all NFG-3645 CVEs resolved" nor a documented risk-acceptance list can be asserted for this
  specific tag — that verification is outstanding. Run a scan against `v7.3.2` before treating
  this release as security-verified; see NFG-3645/NFG-3893 for the CVE list to check against.

### Added
- Auth0 JWT verifier (NFG-3957) — reusable Auth0 JWT verification, including multi-tenant M2M
  token acceptance.

### Excluded
- Multi-issuer JWT verification (NFG-4177) — still in progress on the `uat` branch
  (version `7.3.2.beta1`); ships in a later release.
