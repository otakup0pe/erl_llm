-module(erl_llm).

-export([contract_version/0, chat/1, chat/2]).
-export([validate_result/1, validate_embedding_result/1, validate_outcome/1]).
-export([
    new_tool/1,
    tool_name/1,
    tool_description/1,
    tool_parameters/1,
    tool_strict/1
]).
-export([
    new_tool_call/1,
    tool_call_id/1,
    tool_call_name/1,
    tool_call_arguments/1
]).
-export([
    new_message/1,
    message_role/1,
    message_content/1,
    message_tool_calls/1,
    message_tool_call_id/1
]).
-export([
    new_output/1,
    output_index/1,
    output_message/1,
    output_finish_reason/1
]).
-export([
    new_usage/1,
    usage_input_tokens/1,
    usage_output_tokens/1,
    usage_total_tokens/1
]).
-export([
    new_response/1,
    response_id/1,
    response_model/1,
    response_outputs/1,
    response_usage/1,
    response_cost/1,
    response_request_id/1
]).
-export([
    new_embedding/1,
    embedding_index/1,
    embedding_vector/1,
    new_embedding_response/1,
    embedding_response_model/1,
    embedding_response_embeddings/1,
    embedding_response_usage/1,
    embedding_response_request_id/1
]).
-export([
    new_error/1,
    error_type/1,
    error_code/1,
    error_message/1,
    error_metadata/1
]).
-export([provider_data/2]).
-export_type([
    role/0,
    finish_reason/0,
    tool/0,
    tool_call/0,
    message/0,
    output/0,
    usage/0,
    response/0,
    embedding/0,
    embedding_response/0,
    error/0
]).

-type provider_data() :: #{atom() => term()}.
-type role() :: system | user | assistant | tool.
-type finish_reason() ::
    stop | tool_calls | length | content_filter |
    {provider, binary()} | undefined.

-type tool_config() :: #{
    name := binary(),
    description => binary(),
    parameters => map(),
    strict => boolean(),
    provider_data => provider_data()
}.
-opaque tool() :: #{
    '$erl_llm' := tool,
    name := binary(),
    description := binary(),
    parameters := map(),
    strict := boolean(),
    provider_data := provider_data()
}.

-type tool_call_config() :: #{
    id := binary(),
    name := binary(),
    arguments := map(),
    provider_data => provider_data()
}.
-opaque tool_call() :: #{
    '$erl_llm' := tool_call,
    id := binary(),
    name := binary(),
    arguments := map(),
    provider_data := provider_data()
}.

-type message_config() :: #{
    role := role(),
    content => binary() | undefined,
    tool_calls => [tool_call()],
    tool_call_id => binary() | undefined,
    provider_data => provider_data()
}.
-opaque message() :: #{
    '$erl_llm' := message,
    role := role(),
    content := binary() | undefined,
    tool_calls := [tool_call()],
    tool_call_id := binary() | undefined,
    provider_data := provider_data()
}.

-type output_config() :: #{
    index => non_neg_integer(),
    message := message(),
    finish_reason => finish_reason(),
    provider_data => provider_data()
}.
-opaque output() :: #{
    '$erl_llm' := output,
    index := non_neg_integer(),
    message := message(),
    finish_reason := finish_reason(),
    provider_data := provider_data()
}.

-type usage_config() :: #{
    input_tokens => non_neg_integer(),
    output_tokens => non_neg_integer(),
    total_tokens => non_neg_integer(),
    provider_data => provider_data()
}.
-opaque usage() :: #{
    '$erl_llm' := usage,
    input_tokens := non_neg_integer(),
    output_tokens := non_neg_integer(),
    total_tokens := non_neg_integer(),
    provider_data := provider_data()
}.

-type response_config() :: #{
    id => binary() | undefined,
    model => binary() | undefined,
    outputs := [output()],
    usage => usage(),
    cost => number() | undefined,
    request_id => binary() | undefined,
    provider_data => provider_data()
}.
-opaque response() :: #{
    '$erl_llm' := response,
    id := binary() | undefined,
    model := binary() | undefined,
    outputs := [output()],
    usage := usage(),
    cost := number() | undefined,
    request_id := binary() | undefined,
    provider_data := provider_data()
}.

-type embedding_config() :: #{
    index => non_neg_integer(),
    vector := [number()],
    provider_data => provider_data()
}.
-opaque embedding() :: #{
    '$erl_llm' := embedding,
    index := non_neg_integer(),
    vector := [number()],
    provider_data := provider_data()
}.

-type embedding_response_config() :: #{
    model => binary() | undefined,
    embeddings := [embedding()],
    usage => usage(),
    request_id => binary() | undefined,
    provider_data => provider_data()
}.
-opaque embedding_response() :: #{
    '$erl_llm' := embedding_response,
    model := binary() | undefined,
    embeddings := [embedding()],
    usage := usage(),
    request_id := binary() | undefined,
    provider_data := provider_data()
}.

-type error_config() :: #{
    type := atom(),
    code => integer() | undefined,
    message := binary(),
    metadata => map()
}.
-opaque error() :: #{
    '$erl_llm' := error,
    type := atom(),
    code := integer() | undefined,
    message := binary(),
    metadata := map()
}.

-spec contract_version() -> 2.
contract_version() ->
    2.

-spec chat([message()]) ->
    {ok, response()} | {error, error()} | {error, term()}.
chat(Messages) ->
    chat(Messages, #{}).

-spec chat([message()], map()) ->
    {ok, response()} | {error, error()} | {error, term()}.
chat(Messages, Opts) when is_list(Messages), is_map(Opts) ->
    case lists:all(fun valid_message/1, Messages) of
        true -> chat_valid(Messages, Opts);
        false ->
            {error, new_error(#{
                type => invalid_request,
                message => <<"chat requires neutral messages">>,
                metadata => #{source => local, reason => invalid_messages}
            })}
    end.

chat_valid(Messages, #{backend := Backend} = Opts) when is_atom(Backend) ->
    case code:ensure_loaded(Backend) of
        {module, Backend} ->
            dispatch_loaded_backend(Backend, Messages, Opts);
        {error, Reason} ->
            {error, {backend_unavailable, Backend, Reason}}
    end;
chat_valid(_Messages, _Opts) ->
    {error, new_error(#{
        type => invalid_request,
        message => <<"chat requires a backend module">>,
        metadata => #{source => local}
    })}.

dispatch_loaded_backend(Backend, Messages, Opts) ->
    case erlang:function_exported(Backend, contract_version, 0) of
        true ->
            ExpectedVersion = contract_version(),
            case Backend:contract_version() of
                ExpectedVersion ->
                    validate_and_send(Backend, Messages, Opts);
                Version ->
                    {error, {backend_contract_mismatch,
                             Backend, Version, ExpectedVersion}}
            end;
        false ->
            {error, {invalid_backend, Backend, missing_contract_version}}
    end.

validate_and_send(Backend, Messages, Opts) ->
    case runtime_options(Opts) of
        {ok, MaxRetries, Backoff, BackendOpts} ->
            case validate_backend_opts(Backend, BackendOpts) of
                ok ->
                    send(
                        Backend, Messages, BackendOpts,
                        0, MaxRetries, Backoff);
                {error, _Reason} = Error ->
                    Error;
                Other ->
                    invalid_provider_return(
                        Backend,
                        {invalid_validate_chat_opts_return, Other})
            end;
        {error, Reason} ->
            {error, new_error(#{
                type => invalid_request,
                message => <<"invalid erl_llm runtime option">>,
                metadata => #{
                    source => local,
                    reason => {invalid_runtime_option, Reason}
                }
            })}
    end.

runtime_options(Opts) ->
    MaxRetries = maps:get(max_retries, Opts, 0),
    Backoff = maps:get(backoff, Opts, #{}),
    case validate_max_retries(MaxRetries) of
        ok ->
            case erl_llm_backoff:validate(Backoff) of
                ok ->
                    BackendOpts = maps:without(
                        [backend, max_retries, backoff], Opts),
                    {ok, MaxRetries, Backoff, BackendOpts};
                {error, Reason} ->
                    {error, {backoff, Reason}}
            end;
        {error, Reason} ->
            {error, Reason}
    end.

validate_max_retries(MaxRetries)
  when is_integer(MaxRetries), MaxRetries >= 0 ->
    ok;
validate_max_retries(_MaxRetries) ->
    {error, max_retries}.

validate_backend_opts(Backend, Opts) ->
    case erlang:function_exported(Backend, validate_chat_opts, 1) of
        true -> Backend:validate_chat_opts(Opts);
        false -> ok
    end.

invalid_provider_return(Backend, Reason) ->
    {error, new_error(#{
        type => invalid_provider_return,
        message => <<"backend violated the erl_llm contract">>,
        metadata => #{
            source => local,
            backend => Backend,
            reason => Reason
        }
    })}.

send(Backend, Messages, BackendOpts, Attempt, MaxRetries, Backoff) ->
    Result = Backend:send_chat(Messages, BackendOpts),
    case validate_result(Result) of
        ok ->
            maybe_retry(
                Result, Backend, Messages, BackendOpts,
                Attempt, MaxRetries, Backoff);
        {error, Reason} ->
            invalid_provider_return(Backend, Reason)
    end.

maybe_retry(
    {error, Error} = Result, Backend, Messages, BackendOpts,
    Attempt, MaxRetries, Backoff
) when Attempt < MaxRetries ->
    case erl_llm_retry:retryable(Error) of
        true ->
            Delay = erl_llm_retry:delay(
                Error, #{attempt => Attempt, backoff => Backoff}),
            timer:sleep(Delay),
            send(
                Backend, Messages, BackendOpts,
                Attempt + 1, MaxRetries, Backoff);
        false ->
            Result
    end;
maybe_retry(Result, _Backend, _Messages, _BackendOpts,
            _Attempt, _MaxRetries, _Backoff) ->
    Result.

-spec validate_result(term()) ->
    ok |
    {error, {invalid_response, term()} |
            {invalid_error, term()} |
            {invalid_provider_return, term()}}.
validate_result({ok, Response}) ->
    case valid_response(Response) of
        true -> ok;
        false -> {error, {invalid_response, Response}}
    end;
validate_result({error, Error}) ->
    case valid_error(Error) of
        true -> ok;
        false -> {error, {invalid_error, Error}}
    end;
validate_result(Other) ->
    {error, {invalid_provider_return, Other}}.

-spec validate_embedding_result(term()) ->
    ok |
    {error, {invalid_embedding_response, term()} |
            {invalid_error, term()} |
            {invalid_provider_return, term()}}.
validate_embedding_result({ok, Response}) ->
    case valid_embedding_response(Response) of
        true -> ok;
        false -> {error, {invalid_embedding_response, Response}}
    end;
validate_embedding_result({error, Error}) ->
    case valid_error(Error) of
        true -> ok;
        false -> {error, {invalid_error, Error}}
    end;
validate_embedding_result(Other) ->
    {error, {invalid_provider_return, Other}}.

-spec validate_outcome(term()) ->
    ok |
    {error, {invalid_error, term()} | {invalid_provider_return, term()}}.
validate_outcome({ok, _Payload}) ->
    ok;
validate_outcome({error, Error}) ->
    case valid_error(Error) of
        true -> ok;
        false -> {error, {invalid_error, Error}}
    end;
validate_outcome(Other) ->
    {error, {invalid_provider_return, Other}}.

-spec new_tool(tool_config()) -> tool().
new_tool(#{name := Name} = Config) when is_binary(Name) ->
    Tool = #{
        '$erl_llm' => tool,
        name => Name,
        description => maps:get(description, Config, <<>>),
        parameters => maps:get(parameters, Config, #{}),
        strict => maps:get(strict, Config, false),
        provider_data => maps:get(provider_data, Config, #{})
    },
    true = valid_tool(Tool),
    Tool.

-spec tool_name(tool()) -> binary().
tool_name(#{'$erl_llm' := tool, name := Name}) -> Name.

-spec tool_description(tool()) -> binary().
tool_description(#{'$erl_llm' := tool, description := Description}) ->
    Description.

-spec tool_parameters(tool()) -> map().
tool_parameters(#{'$erl_llm' := tool, parameters := Parameters}) ->
    Parameters.

-spec tool_strict(tool()) -> boolean().
tool_strict(#{'$erl_llm' := tool, strict := Strict}) -> Strict.

-spec new_tool_call(tool_call_config()) -> tool_call().
new_tool_call(#{id := Id, name := Name, arguments := Arguments} = Config)
  when is_binary(Id), is_binary(Name), is_map(Arguments) ->
    ToolCall = #{
        '$erl_llm' => tool_call,
        id => Id,
        name => Name,
        arguments => Arguments,
        provider_data => maps:get(provider_data, Config, #{})
    },
    true = valid_tool_call(ToolCall),
    ToolCall.

-spec tool_call_id(tool_call()) -> binary().
tool_call_id(#{'$erl_llm' := tool_call, id := Id}) -> Id.

-spec tool_call_name(tool_call()) -> binary().
tool_call_name(#{'$erl_llm' := tool_call, name := Name}) -> Name.

-spec tool_call_arguments(tool_call()) -> map().
tool_call_arguments(#{'$erl_llm' := tool_call, arguments := Arguments}) ->
    Arguments.

-spec new_message(message_config()) -> message().
new_message(#{role := Role} = Config)
  when Role =:= system; Role =:= user; Role =:= assistant; Role =:= tool ->
    Message = #{
        '$erl_llm' => message,
        role => Role,
        content => maps:get(content, Config, undefined),
        tool_calls => maps:get(tool_calls, Config, []),
        tool_call_id => maps:get(tool_call_id, Config, undefined),
        provider_data => maps:get(provider_data, Config, #{})
    },
    true = valid_message(Message),
    Message.

-spec message_role(message()) -> role().
message_role(#{'$erl_llm' := message, role := Role}) -> Role.

-spec message_content(message()) -> binary() | undefined.
message_content(#{'$erl_llm' := message, content := Content}) -> Content.

-spec message_tool_calls(message()) -> [tool_call()].
message_tool_calls(#{'$erl_llm' := message, tool_calls := ToolCalls}) ->
    ToolCalls.

-spec message_tool_call_id(message()) -> binary() | undefined.
message_tool_call_id(#{'$erl_llm' := message, tool_call_id := ToolCallId}) ->
    ToolCallId.

-spec new_output(output_config()) -> output().
new_output(#{message := Message} = Config) ->
    Output = #{
        '$erl_llm' => output,
        index => maps:get(index, Config, 0),
        message => Message,
        finish_reason => maps:get(finish_reason, Config, undefined),
        provider_data => maps:get(provider_data, Config, #{})
    },
    true = valid_output(Output),
    Output.

-spec output_index(output()) -> non_neg_integer().
output_index(#{'$erl_llm' := output, index := Index}) -> Index.

-spec output_message(output()) -> message().
output_message(#{'$erl_llm' := output, message := Message}) -> Message.

-spec output_finish_reason(output()) -> finish_reason().
output_finish_reason(
    #{'$erl_llm' := output, finish_reason := FinishReason}
) ->
    FinishReason.

-spec new_usage(usage_config()) -> usage().
new_usage(Config) when is_map(Config) ->
    Input = maps:get(input_tokens, Config, 0),
    Output = maps:get(output_tokens, Config, 0),
    Usage = #{
        '$erl_llm' => usage,
        input_tokens => Input,
        output_tokens => Output,
        total_tokens => maps:get(total_tokens, Config, Input + Output),
        provider_data => maps:get(provider_data, Config, #{})
    },
    true = valid_usage(Usage),
    Usage.

-spec usage_input_tokens(usage()) -> non_neg_integer().
usage_input_tokens(#{'$erl_llm' := usage, input_tokens := Tokens}) -> Tokens.

-spec usage_output_tokens(usage()) -> non_neg_integer().
usage_output_tokens(#{'$erl_llm' := usage, output_tokens := Tokens}) -> Tokens.

-spec usage_total_tokens(usage()) -> non_neg_integer().
usage_total_tokens(#{'$erl_llm' := usage, total_tokens := Tokens}) -> Tokens.

-spec new_response(response_config()) -> response().
new_response(#{outputs := Outputs} = Config) when is_list(Outputs) ->
    Response = #{
        '$erl_llm' => response,
        id => maps:get(id, Config, undefined),
        model => maps:get(model, Config, undefined),
        outputs => Outputs,
        usage => maps:get(usage, Config, new_usage(#{})),
        cost => maps:get(cost, Config, undefined),
        request_id => maps:get(request_id, Config, undefined),
        provider_data => maps:get(provider_data, Config, #{})
    },
    true = valid_response(Response),
    Response.

-spec response_id(response()) -> binary() | undefined.
response_id(#{'$erl_llm' := response, id := Id}) -> Id.

-spec response_model(response()) -> binary() | undefined.
response_model(#{'$erl_llm' := response, model := Model}) -> Model.

-spec response_outputs(response()) -> [output()].
response_outputs(#{'$erl_llm' := response, outputs := Outputs}) -> Outputs.

-spec response_usage(response()) -> usage().
response_usage(#{'$erl_llm' := response, usage := Usage}) -> Usage.

-spec response_cost(response()) -> number() | undefined.
response_cost(#{'$erl_llm' := response, cost := Cost}) -> Cost.

-spec response_request_id(response()) -> binary() | undefined.
response_request_id(#{'$erl_llm' := response, request_id := RequestId}) ->
    RequestId.

-spec new_embedding(embedding_config()) -> embedding().
new_embedding(#{vector := Vector} = Config) when is_list(Vector) ->
    Embedding = #{
        '$erl_llm' => embedding,
        index => maps:get(index, Config, 0),
        vector => Vector,
        provider_data => maps:get(provider_data, Config, #{})
    },
    true = valid_embedding(Embedding),
    Embedding.

-spec embedding_index(embedding()) -> non_neg_integer().
embedding_index(#{'$erl_llm' := embedding, index := Index}) -> Index.

-spec embedding_vector(embedding()) -> [number()].
embedding_vector(#{'$erl_llm' := embedding, vector := Vector}) -> Vector.

-spec new_embedding_response(embedding_response_config()) ->
    embedding_response().
new_embedding_response(#{embeddings := Embeddings} = Config)
  when is_list(Embeddings) ->
    Response = #{
        '$erl_llm' => embedding_response,
        model => maps:get(model, Config, undefined),
        embeddings => Embeddings,
        usage => maps:get(usage, Config, new_usage(#{})),
        request_id => maps:get(request_id, Config, undefined),
        provider_data => maps:get(provider_data, Config, #{})
    },
    true = valid_embedding_response(Response),
    Response.

-spec embedding_response_model(embedding_response()) ->
    binary() | undefined.
embedding_response_model(
    #{'$erl_llm' := embedding_response, model := Model}
) -> Model.

-spec embedding_response_embeddings(embedding_response()) -> [embedding()].
embedding_response_embeddings(
    #{'$erl_llm' := embedding_response, embeddings := Embeddings}
) -> Embeddings.

-spec embedding_response_usage(embedding_response()) -> usage().
embedding_response_usage(
    #{'$erl_llm' := embedding_response, usage := Usage}
) -> Usage.

-spec embedding_response_request_id(embedding_response()) ->
    binary() | undefined.
embedding_response_request_id(
    #{'$erl_llm' := embedding_response, request_id := RequestId}
) -> RequestId.

-spec new_error(error_config()) -> error().
new_error(#{type := Type, message := Message} = Config)
  when is_atom(Type), is_binary(Message) ->
    Error = #{
        '$erl_llm' => error,
        type => Type,
        code => maps:get(code, Config, undefined),
        message => Message,
        metadata => maps:get(metadata, Config, #{})
    },
    true = valid_error(Error),
    Error.

-spec error_type(error()) -> atom().
error_type(#{'$erl_llm' := error, type := Type}) -> Type.

-spec error_code(error()) -> integer() | undefined.
error_code(#{'$erl_llm' := error, code := Code}) -> Code.

-spec error_message(error()) -> binary().
error_message(#{'$erl_llm' := error, message := Message}) -> Message.

-spec error_metadata(error()) -> map().
error_metadata(#{'$erl_llm' := error, metadata := Metadata}) -> Metadata.

-spec provider_data(
    tool() | tool_call() | message() | output() | usage() | response() |
    embedding() | embedding_response(),
    atom()
) -> {ok, term()} | error.
provider_data(#{'$erl_llm' := _Tag, provider_data := Data}, Provider)
  when is_map(Data), is_atom(Provider) ->
    maps:find(Provider, Data).

valid_embedding_response(#{
    '$erl_llm' := embedding_response,
    model := Model,
    embeddings := Embeddings,
    usage := Usage,
    request_id := RequestId,
    provider_data := ProviderData
}) ->
    (is_binary(Model) orelse Model =:= undefined) andalso
    is_list(Embeddings) andalso
    lists:all(fun valid_embedding/1, Embeddings) andalso
    valid_usage(Usage) andalso
    (is_binary(RequestId) orelse RequestId =:= undefined) andalso
    valid_provider_data(ProviderData);
valid_embedding_response(_) ->
    false.

valid_embedding(#{
    '$erl_llm' := embedding,
    index := Index,
    vector := Vector,
    provider_data := ProviderData
}) ->
    is_integer(Index) andalso Index >= 0 andalso
    is_list(Vector) andalso Vector =/= [] andalso
    lists:all(fun is_number/1, Vector) andalso
    valid_provider_data(ProviderData);
valid_embedding(_) ->
    false.

valid_response(#{
    '$erl_llm' := response,
    id := Id,
    model := Model,
    outputs := Outputs,
    usage := Usage,
    cost := Cost,
    request_id := RequestId,
    provider_data := ProviderData
}) ->
    (is_binary(Id) orelse Id =:= undefined) andalso
    (is_binary(Model) orelse Model =:= undefined) andalso
    is_list(Outputs) andalso
    lists:all(fun valid_output/1, Outputs) andalso
    valid_usage(Usage) andalso
    (is_number(Cost) orelse Cost =:= undefined) andalso
    (is_binary(RequestId) orelse RequestId =:= undefined) andalso
    valid_provider_data(ProviderData);
valid_response(_) ->
    false.

valid_output(#{
    '$erl_llm' := output,
    index := Index,
    message := Message,
    finish_reason := FinishReason,
    provider_data := ProviderData
}) ->
    is_integer(Index) andalso Index >= 0 andalso
    valid_message(Message) andalso
    valid_finish_reason(FinishReason) andalso
    valid_provider_data(ProviderData);
valid_output(_) ->
    false.

valid_message(#{
    '$erl_llm' := message,
    role := Role,
    content := Content,
    tool_calls := ToolCalls,
    tool_call_id := ToolCallId,
    provider_data := ProviderData
}) ->
    valid_role(Role) andalso
    (is_binary(Content) orelse Content =:= undefined) andalso
    is_list(ToolCalls) andalso
    lists:all(fun valid_tool_call/1, ToolCalls) andalso
    (is_binary(ToolCallId) orelse ToolCallId =:= undefined) andalso
    valid_message_shape(Role, Content, ToolCalls, ToolCallId) andalso
    valid_provider_data(ProviderData);
valid_message(_) ->
    false.

valid_message_shape(system, Content, [], undefined) ->
    is_binary(Content);
valid_message_shape(user, Content, [], undefined) ->
    is_binary(Content);
valid_message_shape(assistant, Content, _ToolCalls, undefined) ->
    is_binary(Content) orelse Content =:= undefined;
valid_message_shape(tool, Content, [], ToolCallId) ->
    is_binary(Content) andalso is_binary(ToolCallId);
valid_message_shape(_, _, _, _) ->
    false.

valid_tool(#{
    '$erl_llm' := tool,
    name := Name,
    description := Description,
    parameters := Parameters,
    strict := Strict,
    provider_data := ProviderData
}) ->
    is_binary(Name) andalso
    is_binary(Description) andalso
    is_map(Parameters) andalso
    is_boolean(Strict) andalso
    valid_provider_data(ProviderData).

valid_tool_call(#{
    '$erl_llm' := tool_call,
    id := Id,
    name := Name,
    arguments := Arguments,
    provider_data := ProviderData
}) ->
    is_binary(Id) andalso
    is_binary(Name) andalso
    is_map(Arguments) andalso
    valid_provider_data(ProviderData);
valid_tool_call(_) ->
    false.

valid_usage(#{
    '$erl_llm' := usage,
    input_tokens := Input,
    output_tokens := Output,
    total_tokens := Total,
    provider_data := ProviderData
}) ->
    is_integer(Input) andalso Input >= 0 andalso
    is_integer(Output) andalso Output >= 0 andalso
    is_integer(Total) andalso Total >= 0 andalso
    valid_provider_data(ProviderData);
valid_usage(_) ->
    false.

valid_error(#{
    '$erl_llm' := error,
    type := Type,
    code := Code,
    message := Message,
    metadata := Metadata
}) ->
    is_atom(Type) andalso
    (is_integer(Code) orelse Code =:= undefined) andalso
    is_binary(Message) andalso
    is_map(Metadata) andalso
    is_boolean(maps:get(retryable, Metadata, false));
valid_error(_) ->
    false.

valid_role(system) -> true;
valid_role(user) -> true;
valid_role(assistant) -> true;
valid_role(tool) -> true;
valid_role(_) -> false.

valid_finish_reason(stop) -> true;
valid_finish_reason(tool_calls) -> true;
valid_finish_reason(length) -> true;
valid_finish_reason(content_filter) -> true;
valid_finish_reason({provider, Reason}) -> is_binary(Reason);
valid_finish_reason(undefined) -> true;
valid_finish_reason(_) -> false.

valid_provider_data(Data) when is_map(Data) ->
    lists:all(fun is_atom/1, maps:keys(Data));
valid_provider_data(_) ->
    false.
