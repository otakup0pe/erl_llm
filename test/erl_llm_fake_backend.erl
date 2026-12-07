-module(erl_llm_fake_backend).
-behaviour(erl_llm_backend).

-export([
    contract_version/0,
    id/0,
    capabilities/0,
    validate_chat_opts/1,
    send_chat/2
]).

contract_version() -> erl_llm:contract_version().
id() -> fake.
capabilities() -> [chat, tools].

validate_chat_opts(Opts) ->
    Controller = maps:get(controller, Opts),
    Controller ! {backend_validate_opts, self(), Opts},
    ok.

send_chat(Messages, Opts) ->
    Controller = maps:get(controller, Opts),
    Controller ! {backend_attempt, self(), Messages, Opts},
    receive
        {backend_reply, Result} -> Result
    end.
