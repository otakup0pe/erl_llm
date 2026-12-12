# erl_llm

[![CI](https://github.com/otakup0pe/erl_llm/actions/workflows/ci.yml/badge.svg)](https://github.com/otakup0pe/erl_llm/actions/workflows/ci.yml)
[![Maintenance](https://img.shields.io/maintenance/yes/2026.svg)](https://github.com/otakup0pe/erl_llm)
[![Release](https://img.shields.io/github/v/release/otakup0pe/erl_llm)](https://github.com/otakup0pe/erl_llm/releases)
[![License](https://img.shields.io/badge/License-Apache_2.0-blue.svg)](LICENSE)

Provider-neutral Erlang contracts and a minimal runtime for LLM APIs.

Provider adapters such as [erl_openrouter](https://github.com/otakup0pe/erl_openrouter)
and [erl_anthropic](https://github.com/otakup0pe/erl_anthropic) translate requests
and responses at the provider boundary. [Lachesis](https://github.com/otakup0pe/lachesis)
owns route selection, failover and circuit breakers. [Klotho](https://github.com/otakup0pe/klotho)
runs agent tool-use loops, and [Moirai](https://github.com/otakup0pe/moirai) wires
the components into a reference harness.

## Install

Use OTP 27 or newer and rebar3. Add the Git dependency to `rebar.config`
using a tag from the [releases](https://github.com/otakup0pe/erl_llm/releases) page.

```erlang
{deps, [
    {erl_llm, {git, "https://github.com/otakup0pe/erl_llm.git", {tag, "0.1.0"}}}
]}.
```

Add `erl_llm` to your application's `applications` list in `src/<app>.app.src`.

## Quick start

Save this deterministic backend as `src/hello_backend.erl` in your application.
It requires no credentials or network access.

```erlang
-module(hello_backend).
-behaviour(erl_llm_backend).
-export([contract_version/0, id/0, capabilities/0, send_chat/2]).

contract_version() -> 2.
id() -> hello.
capabilities() -> [chat].

send_chat(_Messages, _Options) ->
    Reply = erl_llm:new_message(#{role => assistant, content => <<"Hello!">>}),
    Output = erl_llm:new_output(#{message => Reply, finish_reason => stop}),
    {ok, erl_llm:new_response(#{outputs => [Output]})}.
```

Run `rebar3 shell` and enter the following expressions.

```erlang
Message = erl_llm:new_message(#{role => user, content => <<"Say hello">>}).
{ok, Response} = erl_llm:chat([Message], #{backend => hello_backend}).
[Output] = erl_llm:response_outputs(Response).
erl_llm:message_content(erl_llm:output_message(Output)).
```

The final expression returns `<<"Hello!">>`.

## Public contract

- A backend implements `contract_version/0`, `id/0`, `capabilities/0` and
  `send_chat/2`. The integer contract version (currently `2`) describes the
  callback and payload contract independently of the package's SemVer.
- Each `send_chat/2` call makes one upstream attempt. Backends can validate
  options with `validate_chat_opts/1`. Backends that advertise `embeddings`
  implement `send_embeddings/2`, also for one attempt, and may implement
  `validate_embedding_opts/1`.
- `erl_llm:chat/2` uses `backend`, `max_retries` and `backoff` locally. The backend
  receives the remaining options after validation. Retries default to zero.
  When enabled, the same backend retries eligible neutral errors using capped
  exponential backoff (1,000 ms base, 60,000 ms cap, 0.5 jitter by default). A
  longer `retry_after_ms` from the error can extend the delay.
- Construct opaque messages, outputs, responses and errors with `new_*`
  and read them through their accessors. Use `provider_data/2` for a specific
  provider's extensions on supported values. It returns `{ok, Value}` or `error`.
- Return `{ok, Response}` or `{error, Error}` from send callbacks. Invalid callback
  results become a neutral `invalid_provider_return` error in `chat/2`. Invalid
  constructor inputs and exceptions raised by a backend can raise to the caller.
- Capabilities describe what the adapter supports. The neutral chat runtime
  handles retries for chat. Orchestrators implement `chat/2` and can expose
  `embeddings/2` through the separate [orchestrator behaviour](src/erl_llm_orchestrator.erl).

For the latest release, see the [generated API reference](https://otakup0pe.github.io/erl_llm/).

See the [runtime API and types](src/erl_llm.erl) and
[backend behaviour](src/erl_llm_backend.erl) for the full specs.

## Development

With Docker Compose, `make test` runs EUnit, Dialyzer and coverage in the
pinned test environment. `make docs` generates the HTML API reference under
`doc/`.

## Note on AI Usage

This project has been developed with AI assistance. Contributions
making use of AI generated content are welcome, however they _must_ be
human reviewed prior to submission as pull requests, or issues. All
contributors must be able to fully explain and defend any AI generated
code, documentation, issues, or tests they submit. Contributions
making use of AI must have this explicitly declared in the pull
request or issue. This also applies to utilization of AI for reviewing
of pull requests.

## Feedback, bug-reports, requests, ...

Are all [welcome](https://github.com/otakup0pe/erl_llm/issues)!

## License

Apache License 2.0. See [LICENSE](LICENSE).
