-module(erl_llm_contract_tests).

-include_lib("eunit/include/eunit.hrl").

contract_version_test() ->
    ?assertEqual(2, erl_llm:contract_version()).

opaque_tool_contract_test() ->
    Tool = erl_llm:new_tool(#{
        name => <<"lookup">>,
        description => <<"Look up a value">>,
        parameters => #{<<"type">> => <<"object">>},
        strict => true
    }),
    ?assertEqual(<<"lookup">>, erl_llm:tool_name(Tool)),
    ?assertEqual(<<"Look up a value">>, erl_llm:tool_description(Tool)),
    ?assertEqual(
        #{<<"type">> => <<"object">>},
        erl_llm:tool_parameters(Tool)),
    ?assertEqual(true, erl_llm:tool_strict(Tool)).

new_tool_rejects_invalid_optional_fields_test() ->
    ?assertException(
        error,
        {badmatch, false},
        erl_llm:new_tool(#{name => <<"lookup">>, description => invalid})).

new_tool_call_rejects_invalid_provider_data_test() ->
    ?assertException(
        error,
        {badmatch, false},
        erl_llm:new_tool_call(#{
            id => <<"call-1">>,
            name => <<"lookup">>,
            arguments => #{},
            provider_data => invalid
        })).

new_error_rejects_invalid_optional_fields_test() ->
    ?assertException(
        error,
        {badmatch, false},
        erl_llm:new_error(#{
            type => timeout,
            message => <<"timed out">>,
            code => <<"500">>
        })).

new_error_rejects_non_boolean_retryable_test() ->
    ?assertException(
        error,
        {badmatch, false},
        erl_llm:new_error(#{
            type => timeout,
            message => <<"timed out">>,
            metadata => #{retryable => <<"true">>}
        })).

opaque_message_and_tool_call_contract_test() ->
    Call = erl_llm:new_tool_call(#{
        id => <<"call-1">>,
        name => <<"lookup">>,
        arguments => #{<<"key">> => <<"value">>},
        provider_data => #{test_provider => #{wire => preserved}}
    }),
    Message = erl_llm:new_message(#{
        role => assistant,
        content => undefined,
        tool_calls => [Call],
        provider_data => #{test_provider => #{reasoning => <<"opaque">>}}
    }),
    ?assertEqual(assistant, erl_llm:message_role(Message)),
    ?assertEqual(undefined, erl_llm:message_content(Message)),
    ?assertEqual([Call], erl_llm:message_tool_calls(Message)),
    ?assertEqual(undefined, erl_llm:message_tool_call_id(Message)),
    ?assertEqual(<<"call-1">>, erl_llm:tool_call_id(Call)),
    ?assertEqual(<<"lookup">>, erl_llm:tool_call_name(Call)),
    ?assertEqual(
        #{<<"key">> => <<"value">>},
        erl_llm:tool_call_arguments(Call)),
    ?assertEqual(
        {ok, #{reasoning => <<"opaque">>}},
        erl_llm:provider_data(Message, test_provider)),
    ?assertEqual(error, erl_llm:provider_data(Message, other_provider)).

opaque_response_contract_test() ->
    Message = erl_llm:new_message(#{
        role => assistant,
        content => <<"done">>
    }),
    Output = erl_llm:new_output(#{
        index => 0,
        message => Message,
        finish_reason => stop
    }),
    Usage = erl_llm:new_usage(#{
        input_tokens => 2,
        output_tokens => 1,
        provider_data => #{test_provider => #{raw => usage}}
    }),
    Response = erl_llm:new_response(#{
        id => <<"response-1">>,
        model => <<"model-1">>,
        outputs => [Output],
        usage => Usage,
        cost => 0.01,
        request_id => <<"request-1">>,
        provider_data => #{test_provider => #{raw => response}}
    }),
    ?assertEqual(<<"response-1">>, erl_llm:response_id(Response)),
    ?assertEqual(<<"model-1">>, erl_llm:response_model(Response)),
    ?assertEqual([Output], erl_llm:response_outputs(Response)),
    ?assertEqual(Message, erl_llm:output_message(Output)),
    ?assertEqual(stop, erl_llm:output_finish_reason(Output)),
    ?assertEqual(Usage, erl_llm:response_usage(Response)),
    ?assertEqual(2, erl_llm:usage_input_tokens(Usage)),
    ?assertEqual(1, erl_llm:usage_output_tokens(Usage)),
    ?assertEqual(3, erl_llm:usage_total_tokens(Usage)),
    ?assertEqual(0.01, erl_llm:response_cost(Response)),
    ?assertEqual(<<"request-1">>, erl_llm:response_request_id(Response)),
    ?assertEqual(
        {ok, #{raw => response}},
        erl_llm:provider_data(Response, test_provider)).

opaque_embedding_response_contract_test() ->
    Embedding = erl_llm:new_embedding(#{
        index => 0,
        vector => [0.1, -0.2],
        provider_data => #{test_provider => #{raw => embedding}}
    }),
    Usage = erl_llm:new_usage(#{input_tokens => 2, total_tokens => 2}),
    Response = erl_llm:new_embedding_response(#{
        model => <<"embedding-model">>,
        embeddings => [Embedding],
        usage => Usage,
        request_id => <<"embedding-request">>,
        provider_data => #{test_provider => #{raw => response}}
    }),
    ?assertEqual(0, erl_llm:embedding_index(Embedding)),
    ?assertEqual([0.1, -0.2], erl_llm:embedding_vector(Embedding)),
    ?assertEqual(
        <<"embedding-model">>,
        erl_llm:embedding_response_model(Response)),
    ?assertEqual(
        [Embedding],
        erl_llm:embedding_response_embeddings(Response)),
    ?assertEqual(Usage, erl_llm:embedding_response_usage(Response)),
    ?assertEqual(
        <<"embedding-request">>,
        erl_llm:embedding_response_request_id(Response)),
    ?assertEqual(
        {ok, #{raw => embedding}},
        erl_llm:provider_data(Embedding, test_provider)),
    ?assertEqual(
        {ok, #{raw => response}},
        erl_llm:provider_data(Response, test_provider)),
    ?assertEqual(ok, erl_llm:validate_embedding_result({ok, Response})).

malformed_embedding_result_fails_conformance_test() ->
    Response = #{
        '$erl_llm' => embedding_response,
        model => <<"embedding-model">>,
        embeddings => [#{'$erl_llm' => embedding,
                         index => 0,
                         vector => not_a_vector,
                         provider_data => #{}}],
        usage => erl_llm:new_usage(#{}),
        request_id => undefined,
        provider_data => #{}
    },
    ?assertEqual(
        {error, {invalid_embedding_response, Response}},
        erl_llm:validate_embedding_result({ok, Response})).

provider_finish_reason_is_explicit_test() ->
    Message = erl_llm:new_message(#{role => assistant}),
    Output = erl_llm:new_output(#{
        message => Message,
        finish_reason => {provider, <<"pause_turn">>}
    }),
    ?assertEqual(
        {provider, <<"pause_turn">>},
        erl_llm:output_finish_reason(Output)).

opaque_error_contract_test() ->
    Error = erl_llm:new_error(#{
        type => rate_limited,
        code => 429,
        message => <<"slow down">>,
        metadata => #{retryable => true}
    }),
    ?assertEqual(rate_limited, erl_llm:error_type(Error)),
    ?assertEqual(429, erl_llm:error_code(Error)),
    ?assertEqual(<<"slow down">>, erl_llm:error_message(Error)),
    ?assertEqual(#{retryable => true}, erl_llm:error_metadata(Error)).

neutral_result_conformance_test() ->
    Response = empty_response(),
    Error = erl_llm:new_error(#{
        type => timeout,
        message => <<"timed out">>
    }),
    ?assertEqual(ok, erl_llm:validate_result({ok, Response})),
    ?assertEqual(ok, erl_llm:validate_result({error, Error})),
    ?assertEqual(ok, erl_llm:validate_outcome({ok, provider_payload})),
    ?assertEqual(ok, erl_llm:validate_outcome({error, Error})).

nested_contract_is_validated_test() ->
    Response = #{
        '$erl_llm' => response,
        id => undefined,
        model => undefined,
        outputs => [#{'$erl_llm' => output,
                      index => 0,
                      message => not_a_message,
                      finish_reason => stop,
                      provider_data => #{}}],
        usage => erl_llm:new_usage(#{}),
        cost => undefined,
        request_id => undefined,
        provider_data => #{}
    },
    ?assertEqual(
        {error, {invalid_response, Response}},
        erl_llm:validate_result({ok, Response})).

malformed_result_fails_conformance_test() ->
    ?assertEqual(
        {error, {invalid_response, #{outputs => []}}},
        erl_llm:validate_result({ok, #{outputs => []}})),
    ?assertEqual(
        {error, {invalid_error, timeout}},
        erl_llm:validate_result({error, timeout})),
    ?assertEqual(
        {error, {invalid_provider_return, ok}},
        erl_llm:validate_result(ok)).

empty_response() ->
    erl_llm:new_response(#{outputs => []}).
