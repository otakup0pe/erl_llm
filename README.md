# erl_llm

Provider-neutral Erlang contracts and a minimal runtime for LLM APIs.

Provider adapters implement `erl_llm_backend`. Its `send_chat/2` callback
performs exactly one upstream attempt. Adapters advertising embeddings also
implement the optional `send_embeddings/2` callback with the same one-attempt
contract. Both operations return opaque, provider-neutral values owned here;
provider-native data remains available through `erl_llm:provider_data/2`.

`erl_llm:chat/2` adds bounded retry without routing, circuit breakers, or
provider selection. Applications that need those policies use an
`erl_llm_orchestrator` implementation such as Lachesis. Orchestrators may also
implement the optional `embeddings/2` operation.

## Usage

```erlang
Message = erl_llm:new_message(#{
    role => user,
    content => <<"What is OTP?">>
}),
erl_llm:chat([Message], #{
    backend => my_llm_backend,
    max_retries => 2,
    backoff => #{base_ms => 250, max_ms => 2000, jitter => 0.25}
}).
```

`backend`, `max_retries`, and `backoff` are runtime controls; other options
are passed to the backend after its optional `validate_chat_opts/1` callback
accepts them. Provider adapters must return values constructed through this
library's neutral constructors.

## Development

OTP 27 or newer is required. The aggregate gate runs EUnit, Dialyzer, and
coverage in the pinned container:

```console
make test
```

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
