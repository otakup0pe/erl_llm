-module(erl_llm_invalid_validator_backend).
-behaviour(erl_llm_backend).

-export([
    contract_version/0,
    id/0,
    capabilities/0,
    validate_chat_opts/1,
    send_chat/2
]).

contract_version() -> erl_llm:contract_version().
id() -> invalid_validator.
capabilities() -> [chat].
validate_chat_opts(_Opts) -> malformed.
send_chat(_Messages, _Opts) -> error(should_not_dispatch).
