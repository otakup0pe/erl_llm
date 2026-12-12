-module(erl_llm).

-moduledoc """
Provider-neutral values and a single-backend chat runtime.

Use the `new_*` constructors to build messages and results. Treat the
returned values as opaque and read them through the accessors in this
module. Adapters can attach extensions under their provider ID and callers
can opt in to them with `provider_data/2`.

`chat/2` validates requests and can retry the selected backend. An
`erl_llm_orchestrator` implementation owns provider selection and failover.
Embedding calls are made through an adapter or orchestrator that implements
the optional embedding callback.
""".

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

-doc """
Return the version of the backend contract. An adapter declares the
contract version it implements independently of its release version.
""".
-spec contract_version() -> 2.
contract_version() ->
    2.

-doc false.
-spec chat([message()]) ->
    {ok, response()} | {error, error()} | {error, term()}.
chat(Messages) ->
    chat(Messages, #{}).

-doc """
Send a conversation through the specified backend.

`backend` is the adapter module. `max_retries` is the number of extra
attempts after the first and defaults to zero. `backoff` accepts the
options documented by `erl_llm_backoff:validate/1`. The runtime consumes
these three keys and passes the remaining options to the adapter.

Successful sends return `{ok, Response}`. A provider failure returns a
neutral error, while an unavailable backend or a contract mismatch
returns a tagged setup reason. An option validator's error is returned
directly. A malformed send result becomes an `invalid_provider_return`
error. Exceptions raised by the adapter propagate to the caller.
""".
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

-doc """
Check a chat result for a valid neutral response or error.
""".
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

-doc """
Check an embedding result for a valid neutral response or error.
""".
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

-doc """
Check a generic result envelope. The success payload can be any term.
The failure payload must be a neutral error.
""".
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

-doc """
Describe a tool for an adapter. `name` is required. `parameters` defaults
to an empty map, `description` to an empty binary and `strict` to `false`.
The adapter translates the definition into the provider's request format.
""".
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

-doc "Return the name used to match a tool call to its definition.".
-spec tool_name(tool()) -> binary().
tool_name(#{'$erl_llm' := tool, name := Name}) -> Name.

-doc """
Return the tool description sent to the model. An omitted description is an
empty binary.
""".
-spec tool_description(tool()) -> binary().
tool_description(#{'$erl_llm' := tool, description := Description}) ->
    Description.

-doc """
Return the parameter schema sent to the adapter. An omitted schema is an
empty map.
""".
-spec tool_parameters(tool()) -> map().
tool_parameters(#{'$erl_llm' := tool, parameters := Parameters}) ->
    Parameters.

-doc "Return whether the tool requests strict schema handling.".
-spec tool_strict(tool()) -> boolean().
tool_strict(#{'$erl_llm' := tool, strict := Strict}) -> Strict.

-doc """
Represent a requested tool invocation. `id` and `name` are binaries and
`arguments` is a decoded map. Use the same ID in the eventual tool reply.
""".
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

-doc "Return the ID used to correlate the invocation with a tool reply.".
-spec tool_call_id(tool_call()) -> binary().
tool_call_id(#{'$erl_llm' := tool_call, id := Id}) -> Id.

-doc "Return the name of the tool to invoke.".
-spec tool_call_name(tool_call()) -> binary().
tool_call_name(#{'$erl_llm' := tool_call, name := Name}) -> Name.

-doc "Return the decoded arguments as a map.".
-spec tool_call_arguments(tool_call()) -> map().
tool_call_arguments(#{'$erl_llm' := tool_call, arguments := Arguments}) ->
    Arguments.

-doc """
Create a message for the selected role.

System and user messages require binary `content`. Assistant messages
may carry binary content, a list of tool calls, or both. A tool reply
requires binary content and the `tool_call_id` of the matching invocation.
Invalid input raises an exception.
""".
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

-doc "Return the role that determines how the message is interpreted.".
-spec message_role(message()) -> role().
message_role(#{'$erl_llm' := message, role := Role}) -> Role.

-doc """
Return the binary content. An assistant message can have `undefined`
content.
""".
-spec message_content(message()) -> binary() | undefined.
message_content(#{'$erl_llm' := message, content := Content}) -> Content.

-doc """
Return the assistant's tool calls. Roles without tool calls return an empty
list.
""".
-spec message_tool_calls(message()) -> [tool_call()].
message_tool_calls(#{'$erl_llm' := message, tool_calls := ToolCalls}) ->
    ToolCalls.

-doc """
Return the invocation ID carried by a tool reply. Other roles return
`undefined`.
""".
-spec message_tool_call_id(message()) -> binary() | undefined.
message_tool_call_id(#{'$erl_llm' := message, tool_call_id := ToolCallId}) ->
    ToolCallId.

-doc """
Wrap one response message. The `index` is non-negative and defaults to
zero. Set `finish_reason` when the reason the provider stopped is known.
Preserve an unmapped provider reason as `{provider, Reason}`.
""".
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

-doc "Return the non-negative index of the output within a response.".
-spec output_index(output()) -> non_neg_integer().
output_index(#{'$erl_llm' := output, index := Index}) -> Index.

-doc "Return the message carried by this output.".
-spec output_message(output()) -> message().
output_message(#{'$erl_llm' := output, message := Message}) -> Message.

-doc """
Return a normalized finish reason, a provider-specific reason, or
`undefined`.
""".
-spec output_finish_reason(output()) -> finish_reason().
output_finish_reason(
    #{'$erl_llm' := output, finish_reason := FinishReason}
) ->
    FinishReason.

-doc """
Create token counts. Input and output counts default to zero. The total
defaults to their sum and may be supplied separately by the adapter.
""".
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

-doc "Return the input token count carried by the usage value.".
-spec usage_input_tokens(usage()) -> non_neg_integer().
usage_input_tokens(#{'$erl_llm' := usage, input_tokens := Tokens}) -> Tokens.

-doc "Return the generated token count carried by the usage value.".
-spec usage_output_tokens(usage()) -> non_neg_integer().
usage_output_tokens(#{'$erl_llm' := usage, output_tokens := Tokens}) -> Tokens.

-doc "Return the supplied total or the sum calculated when usage was constructed.".
-spec usage_total_tokens(usage()) -> non_neg_integer().
usage_total_tokens(#{'$erl_llm' := usage, total_tokens := Tokens}) -> Tokens.

-doc """
Create a chat response from a list of neutral `outputs`. Model, response
ID, request ID and cost are optional. Usage defaults to zero counts.
""".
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

-doc "Return the provider's response identifier when present.".
-spec response_id(response()) -> binary() | undefined.
response_id(#{'$erl_llm' := response, id := Id}) -> Id.

-doc "Return the model reported for the response when present.".
-spec response_model(response()) -> binary() | undefined.
response_model(#{'$erl_llm' := response, model := Model}) -> Model.

-doc "Return the list of neutral outputs supplied by the adapter.".
-spec response_outputs(response()) -> [output()].
response_outputs(#{'$erl_llm' := response, outputs := Outputs}) -> Outputs.

-doc """
Return the response's usage value. An omitted usage value contains zero
counts.
""".
-spec response_usage(response()) -> usage().
response_usage(#{'$erl_llm' := response, usage := Usage}) -> Usage.

-doc "Return the cost reported by the adapter, or `undefined` when omitted.".
-spec response_cost(response()) -> number() | undefined.
response_cost(#{'$erl_llm' := response, cost := Cost}) -> Cost.

-doc "Return the provider request identifier when available for tracing.".
-spec response_request_id(response()) -> binary() | undefined.
response_request_id(#{'$erl_llm' := response, request_id := RequestId}) ->
    RequestId.

-doc """
Create a single indexed embedding. `vector` must be a non-empty list
of numbers. Supply an `index` when representing a batched response.
""".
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

-doc "Return the embedding's non-negative index within the batch.".
-spec embedding_index(embedding()) -> non_neg_integer().
embedding_index(#{'$erl_llm' := embedding, index := Index}) -> Index.

-doc "Return the non-empty list of numeric coordinates.".
-spec embedding_vector(embedding()) -> [number()].
embedding_vector(#{'$erl_llm' := embedding, vector := Vector}) -> Vector.

-doc """
Create an embedding response from a list of neutral `embeddings`.
Model, usage and request ID can accompany the vectors.
""".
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

-doc "Return the model reported for the embedding response when present.".
-spec embedding_response_model(embedding_response()) ->
    binary() | undefined.
embedding_response_model(
    #{'$erl_llm' := embedding_response, model := Model}
) -> Model.

-doc "Return the list of indexed embeddings in the response.".
-spec embedding_response_embeddings(embedding_response()) -> [embedding()].
embedding_response_embeddings(
    #{'$erl_llm' := embedding_response, embeddings := Embeddings}
) -> Embeddings.

-doc """
Return the embedding usage value. An omitted usage value contains zero
counts.
""".
-spec embedding_response_usage(embedding_response()) -> usage().
embedding_response_usage(
    #{'$erl_llm' := embedding_response, usage := Usage}
) -> Usage.

-doc "Return the provider request identifier when available for tracing.".
-spec embedding_response_request_id(embedding_response()) ->
    binary() | undefined.
embedding_response_request_id(
    #{'$erl_llm' := embedding_response, request_id := RequestId}
) -> RequestId.

-doc """
Create a neutral failure with an atom `type` and binary `message`.
`code` is an optional integer. Set a boolean `retryable` in `metadata`
to override the default retry classification. A positive integer
`retry_after_ms` supplies a minimum delay if a retry is made.
""".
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

-doc "Return the neutral failure category used by callers to select a policy.".
-spec error_type(error()) -> atom().
error_type(#{'$erl_llm' := error, type := Type}) -> Type.

-doc "Return the integer error code when the adapter supplies one.".
-spec error_code(error()) -> integer() | undefined.
error_code(#{'$erl_llm' := error, code := Code}) -> Code.

-doc "Return the human-readable description supplied with the error.".
-spec error_message(error()) -> binary().
error_message(#{'$erl_llm' := error, message := Message}) -> Message.

-doc """
Return the error details, including retry overrides and provider hints when
supplied.
""".
-spec error_metadata(error()) -> map().
error_metadata(#{'$erl_llm' := error, metadata := Metadata}) -> Metadata.

-doc """
Find a provider-specific extension in a neutral value.

Returns `{ok, Value}` when `Provider` has an entry and `error` when it
is absent. A consumer needs the provider's contract to interpret the
extension.
""".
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
