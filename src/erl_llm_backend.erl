-module(erl_llm_backend).

-export_type([capability/0]).

-type capability() ::
    chat | streaming | tools | structured_output | embeddings |
    cache_control | reasoning.

-callback contract_version() -> pos_integer().
-callback id() -> atom().
-callback capabilities() -> [capability()].
-callback send_chat([erl_llm:message()], map()) ->
    {ok, erl_llm:response()} | {error, erl_llm:error()}.
-callback validate_chat_opts(map()) -> ok | {error, term()}.
-callback send_embeddings(binary() | [binary()], map()) ->
    {ok, erl_llm:embedding_response()} | {error, erl_llm:error()}.
-callback validate_embedding_opts(map()) -> ok | {error, term()}.

-optional_callbacks([
    validate_chat_opts/1,
    send_embeddings/2,
    validate_embedding_opts/1
]).
