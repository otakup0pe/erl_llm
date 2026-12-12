-module(erl_llm_backoff).

-moduledoc """
Validate exponential backoff options shared by retry policies.
""".

-export([delay/1, delay/2, validate/1]).

-define(DEFAULT_BASE_MS, 1000).
-define(DEFAULT_MAX_MS, 60000).
-define(DEFAULT_JITTER, 0.5).

-doc """
Validate a map containing any of `base_ms`, `max_ms` and `jitter`.
Delays are non-negative integers with `base_ms` no greater than `max_ms`.
Jitter is a number between zero and one. Defaults are 1,000 ms,
60,000 ms and 0.5 respectively.
""".
-spec validate(term()) ->
    ok |
    {error, {unknown_option, atom()} |
            {invalid_value, base_ms | max_ms | jitter} |
            base_above_max |
            not_a_map}.
validate(Opts) when is_map(Opts) ->
    Allowed = [base_ms, max_ms, jitter],
    case [Key || Key <- maps:keys(Opts),
                 not lists:member(Key, Allowed)] of
        [] ->
            validate_values(
                maps:get(base_ms, Opts, ?DEFAULT_BASE_MS),
                maps:get(max_ms, Opts, ?DEFAULT_MAX_MS),
                maps:get(jitter, Opts, ?DEFAULT_JITTER));
        [Key | _] ->
            {error, {unknown_option, Key}}
    end;
validate(_Opts) ->
    {error, not_a_map}.

validate_values(Base, _Max, _Jitter)
  when not is_integer(Base); Base < 0 ->
    {error, {invalid_value, base_ms}};
validate_values(_Base, Max, _Jitter)
  when not is_integer(Max); Max < 0 ->
    {error, {invalid_value, max_ms}};
validate_values(_Base, _Max, Jitter)
  when not is_number(Jitter); Jitter < 0; Jitter > 1 ->
    {error, {invalid_value, jitter}};
validate_values(Base, Max, _Jitter) when Base > Max ->
    {error, base_above_max};
validate_values(_Base, _Max, _Jitter) ->
    ok.

-doc false.
-spec delay(non_neg_integer()) -> non_neg_integer().
delay(Attempt) ->
    delay(Attempt, #{}).

-doc false.
-spec delay(non_neg_integer(), map()) -> non_neg_integer().
delay(Attempt, Opts) when is_integer(Attempt), Attempt >= 0, is_map(Opts) ->
    Base = maps:get(base_ms, Opts, ?DEFAULT_BASE_MS),
    Max = maps:get(max_ms, Opts, ?DEFAULT_MAX_MS),
    Jitter = maps:get(jitter, Opts, ?DEFAULT_JITTER),
    Capped = min(Base * (1 bsl Attempt), Max),
    jitter(Capped, Jitter).

jitter(Delay, +0.0) ->
    Delay;
jitter(Delay, Jitter)
  when is_number(Jitter), Jitter > 0, Jitter =< 1, Delay > 0 ->
    Floor = trunc(Delay * (1 - Jitter)),
    Floor + rand:uniform(Delay - Floor + 1) - 1;
jitter(Delay, _Jitter) ->
    Delay.
