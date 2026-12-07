# AGENTS.md

## Project

`erl_llm` defines provider-neutral Erlang contracts and a minimal runtime for
LLM chat and embeddings. Provider adapters implement `erl_llm_backend`;
routing and failover policy belong in orchestrators such as [lachesis](https://github.com/otakup0pe/lachesis).

## Build and Test

Run the aggregate gate with `make test`. Run Dialyzer alone with
`make dialyzer`. Both execute in the pinned Docker environment.

## Conventions

- OTP 27 or newer.
- `warnings_as_errors` remains enabled.
- `rebar.lock` is the dependency source of truth.
- Provider-native data crosses the boundary only through explicit
  `provider_data` accessors.
- Return structured `{error, Reason}` tuples instead of swallowing failures.
