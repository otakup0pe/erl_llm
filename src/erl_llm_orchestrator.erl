-module(erl_llm_orchestrator).

-callback chat([erl_llm:message()], map()) ->
    {ok, erl_llm:response()} | {error, erl_llm:error()}.
-callback embeddings(binary() | [binary()], map()) ->
    {ok, erl_llm:embedding_response()} | {error, erl_llm:error()}.

-optional_callbacks([embeddings/2]).
