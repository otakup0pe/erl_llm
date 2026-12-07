-module(erl_llm_orchestration_tests).

-include_lib("eunit/include/eunit.hrl").

retryable_error_is_retried_test() ->
    Timeout = erl_llm:new_error(#{
        type => timeout,
        message => <<"timed out">>,
        metadata => #{retryable => true}
    }),
    Success = {ok, empty_response()},
    {Controller, Ref} = controller(self(), [{error, Timeout}, Success]),
    ?assertEqual(
        Success,
        erl_llm:chat(messages(), #{
            backend => erl_llm_fake_backend,
            controller => Controller,
            max_retries => 2,
            backoff => #{base_ms => 0, max_ms => 0, jitter => 0.0}
        })),
    ?assertEqual(2, attempts(Controller, Ref)),
    Controller ! stop.

non_retryable_error_is_not_retried_test() ->
    Invalid = erl_llm:new_error(#{
        type => invalid_request,
        message => <<"bad request">>,
        metadata => #{retryable => false}
    }),
    Result = {error, Invalid},
    {Controller, Ref} = controller(self(), [Result]),
    ?assertEqual(
        Result,
        erl_llm:chat(messages(), #{
            backend => erl_llm_fake_backend,
            controller => Controller,
            max_retries => 3
        })),
    ?assertEqual(1, attempts(Controller, Ref)),
    Controller ! stop.

invalid_retryable_metadata_is_rejected_before_retry_test() ->
    Timeout = erl_llm:new_error(#{type => timeout, message => <<"timed out">>}),
    Malformed = maps:update(metadata, #{retryable => <<"true">>}, Timeout),
    {Controller, Ref} = controller(self(), [{error, Malformed}]),
    try
        {error, Error} = erl_llm:chat(messages(), #{
            backend => erl_llm_fake_backend,
            controller => Controller,
            max_retries => 1
        }),
        ?assertEqual(invalid_provider_return, erl_llm:error_type(Error)),
        ?assertEqual(
            {invalid_error, Malformed},
            maps:get(reason, erl_llm:error_metadata(Error))),
        ?assertEqual(1, attempts(Controller, Ref))
    after
        Controller ! stop
    end.

control_options_do_not_reach_backend_test() ->
    Success = {ok, empty_response()},
    {Controller, Ref} = controller(self(), [Success]),
    ?assertEqual(
        Success,
        erl_llm:chat(messages(), #{
            backend => erl_llm_fake_backend,
            controller => Controller,
            max_retries => 0,
            backoff => #{base_ms => 0},
            rate_limit => caller_owned
        })),
    receive
        {backend_validate_opts, Ref, ValidateOpts} ->
            ?assertEqual(Controller, maps:get(controller, ValidateOpts)),
            ?assertNot(maps:is_key(backend, ValidateOpts)),
            ?assertNot(maps:is_key(max_retries, ValidateOpts)),
            ?assertNot(maps:is_key(backoff, ValidateOpts)),
            ?assertEqual(caller_owned, maps:get(rate_limit, ValidateOpts))
    end,
    receive
        {backend_opts, Ref, SendOpts} ->
            ?assertEqual(ValidateOpts, SendOpts)
    end,
    Controller ! stop.

invalid_message_fails_before_dispatch_test() ->
    ErrorResult = erl_llm:chat(
        [#{<<"role">> => <<"user">>, <<"content">> => <<"raw">>}],
        #{backend => erl_llm_fake_backend}),
    {error, Error} = ErrorResult,
    ?assertEqual(invalid_request, erl_llm:error_type(Error)),
    ?assertEqual(invalid_messages, maps:get(reason, erl_llm:error_metadata(Error))).

unavailable_backend_fails_before_dispatch_test() ->
    ?assertMatch(
        {error, {backend_unavailable, erl_llm_missing_backend, _}},
        erl_llm:chat(messages(), #{backend => erl_llm_missing_backend})).

missing_contract_callback_fails_before_dispatch_test() ->
    ?assertEqual(
        {error, {invalid_backend, lists, missing_contract_version}},
        erl_llm:chat(messages(), #{backend => lists})).

backend_contract_mismatch_fails_before_dispatch_test() ->
    ?assertEqual(
        {error, {backend_contract_mismatch, erl_llm_bad_backend, 999, 2}},
        erl_llm:chat(messages(), #{
            backend => erl_llm_bad_backend,
            max_retries => 0
        })).

invalid_runtime_options_fail_before_dispatch_test_() ->
    Cases = [
        {negative_max_retries, #{max_retries => -1}},
        {non_integer_max_retries, #{max_retries => <<"two">>}},
        {non_map_backoff, #{backoff => invalid}},
        {negative_base, #{backoff => #{base_ms => -1}}},
        {negative_max, #{backoff => #{max_ms => -1}}},
        {base_above_max, #{backoff => #{base_ms => 2, max_ms => 1}}},
        {invalid_jitter, #{backoff => #{jitter => 1.1}}},
        {unknown_backoff_option, #{backoff => #{delay_ms => 1}}}
    ],
    [
        {atom_to_list(Name), ?_test(assert_invalid_runtime_opts(Opts))}
     || {Name, Opts} <- Cases
    ].

malformed_backend_option_validation_is_rejected_test() ->
    {error, Error} = erl_llm:chat(messages(), #{
        backend => erl_llm_invalid_validator_backend
    }),
    ?assertEqual(invalid_provider_return, erl_llm:error_type(Error)),
    ?assertEqual(
        {invalid_validate_chat_opts_return, malformed},
        maps:get(reason, erl_llm:error_metadata(Error))).

assert_invalid_runtime_opts(Opts) ->
    {error, Error} = erl_llm:chat(
        messages(), Opts#{backend => erl_llm_fake_backend}),
    ?assertEqual(invalid_request, erl_llm:error_type(Error)),
    ?assertMatch(
        {invalid_runtime_option, _},
        maps:get(reason, erl_llm:error_metadata(Error))).

messages() ->
    [erl_llm:new_message(#{role => user, content => <<"hello">>})].

empty_response() ->
    erl_llm:new_response(#{outputs => []}).

controller(Test, Replies) ->
    Ref = make_ref(),
    Pid = spawn_link(fun() -> controller_loop(Test, Ref, Replies, 0) end),
    {Pid, Ref}.

controller_loop(Test, Ref, Replies, Count) ->
    receive
        {backend_validate_opts, _Caller, Opts} ->
            Test ! {backend_validate_opts, Ref, Opts},
            controller_loop(Test, Ref, Replies, Count);
        {backend_attempt, Caller, _Messages, Opts} ->
            Test ! {backend_opts, Ref, Opts},
            [Reply | Rest] = Replies,
            Caller ! {backend_reply, Reply},
            controller_loop(Test, Ref, Rest, Count + 1);
        {attempts, Caller} ->
            Caller ! {attempts, Ref, Count},
            controller_loop(Test, Ref, Replies, Count);
        stop ->
            ok
    end.

attempts(Controller, Ref) ->
    Controller ! {attempts, self()},
    receive
        {attempts, Ref, Count} -> Count
    end.
