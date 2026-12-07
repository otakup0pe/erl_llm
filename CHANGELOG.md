# Changelog

Notable changes to erl_llm are recorded here. This project follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/).

## [Unreleased]

### Changed

- Validate retry and backoff controls before backend dispatch.
- Keep runtime-owned options out of backend validation and requests.
- Reject malformed backend validators and opaque constructor inputs.
