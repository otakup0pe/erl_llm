-module(erl_llm_orchestrator).

-moduledoc """
The behaviour implemented by callers that choose an adapter for a request.

An orchestrator can apply routing, retry and failover policy across
adapters while exposing the same neutral chat and embedding values to
its own callers.
""".

-doc """
Run a neutral chat request according to the orchestrator's routing and failure policy.
""".
-callback chat([erl_llm:message()], map()) ->
    {ok, erl_llm:response()} | {error, erl_llm:error()}.
-doc """
Optionally route an embedding request for a single input or a batch.
""".
-callback embeddings(binary() | [binary()], map()) ->
    {ok, erl_llm:embedding_response()} | {error, erl_llm:error()}.

-optional_callbacks([embeddings/2]).
