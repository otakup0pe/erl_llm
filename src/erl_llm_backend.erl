-module(erl_llm_backend).

-moduledoc """
The behaviour implemented by provider adapters.

An adapter translates between provider requests and `erl_llm` values.
Each send callback makes one upstream attempt. The caller, such as
`erl_llm:chat/2` or a route orchestrator, decides whether to retry.
Return structured neutral errors so callers can apply their policy.
""".

-export_type([capability/0]).

-doc """
A feature supported by the adapter. Advertising a feature does not enable it for every provider model.
""".
-type capability() ::
    chat | streaming | tools | structured_output | embeddings |
    cache_control | reasoning.

-doc """
Return the integer version of the neutral contract implemented by this adapter.
""".
-callback contract_version() -> pos_integer().
-doc """
Return the adapter's stable provider identifier. Use it as the key for extensions that the adapter adds to neutral values.
""".
-callback id() -> atom().
-doc """
Report the adapter's supported features so callers can select an adapter for the request.
""".
-callback capabilities() -> [capability()].
-doc """
Make one chat request and translate the result to a neutral response or error.
""".
-callback send_chat([erl_llm:message()], map()) ->
    {ok, erl_llm:response()} | {error, erl_llm:error()}.
-doc """
Optionally validate adapter options before making a chat request. Return `{error, Reason}` to reject an option before sending.
""".
-callback validate_chat_opts(map()) -> ok | {error, term()}.
-doc """
Make one request for a single input or a batch. Implement this callback when advertising `embeddings`.
""".
-callback send_embeddings(binary() | [binary()], map()) ->
    {ok, erl_llm:embedding_response()} | {error, erl_llm:error()}.
-doc """
Optionally validate adapter options before making an embedding request.
""".
-callback validate_embedding_opts(map()) -> ok | {error, term()}.

-optional_callbacks([
    validate_chat_opts/1,
    send_embeddings/2,
    validate_embedding_opts/1
]).
