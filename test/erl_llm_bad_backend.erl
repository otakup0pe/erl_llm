-module(erl_llm_bad_backend).
-behaviour(erl_llm_backend).

-export([contract_version/0, id/0, capabilities/0, send_chat/2]).

contract_version() -> 999.
id() -> bad.
capabilities() -> [chat].
send_chat(_Messages, _Opts) ->
    error(should_not_dispatch).
