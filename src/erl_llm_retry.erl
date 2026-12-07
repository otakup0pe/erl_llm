-module(erl_llm_retry).

-export([retryable/1, delay/2]).

-spec retryable(erl_llm:error()) -> boolean().
retryable(Error) ->
    case maps:find(retryable, erl_llm:error_metadata(Error)) of
        {ok, Retryable} when is_boolean(Retryable) ->
            Retryable;
        error ->
            retryable_by_type(
                erl_llm:error_type(Error), erl_llm:error_code(Error))
    end.

retryable_by_type(timeout, _Code) -> true;
retryable_by_type(connect_failed, _Code) -> true;
retryable_by_type(rate_limited, _Code) -> true;
retryable_by_type(overloaded, _Code) -> true;
retryable_by_type(server_error, Code)
  when Code =:= 500; Code =:= 502; Code =:= 503;
       Code =:= 504; Code =:= 529 ->
    true;
retryable_by_type(Type, _Code) when is_atom(Type) -> false.

-spec delay(erl_llm:error(),
            #{attempt := non_neg_integer(), backoff := map(), _ => _}) ->
    non_neg_integer().
delay(Error, #{attempt := Attempt, backoff := Backoff})
  when is_integer(Attempt), Attempt >= 0, is_map(Backoff) ->
    max(erl_llm_backoff:delay(Attempt, Backoff), retry_after_ms(Error)).

retry_after_ms(Error) ->
    case maps:find(retry_after_ms, erl_llm:error_metadata(Error)) of
        {ok, Ms} when is_integer(Ms), Ms > 0 -> Ms;
        _ -> 0
    end.
