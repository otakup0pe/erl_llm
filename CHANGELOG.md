# Changelog

Notable changes to erl_llm are recorded here. This project follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/).

## [Unreleased]

### Changed

- Run the same non-root Docker test gate locally and in CI.
- Verify the Dockerfile rebar3 version and checksum against its release attestation.
- Document the tagged install, backend contract and API documentation build.

## [0.1.0] - 2026-12-07

### Added

- Provider-neutral Erlang behaviours for backends and orchestrators.
- Opaque constructors and accessors for chat, tools, embeddings, usage and
  errors, with provider extensions kept behind an explicit accessor.
- A single-backend chat runtime with configurable retry and backoff.

### Changed

- Validate retry and backoff controls before backend dispatch.
- Keep runtime-owned options out of backend validation and requests.
- Reject malformed backend validators and opaque constructor inputs.
