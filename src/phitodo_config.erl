-module(phitodo_config).

-include("phitodo.hrl").

-export([
    load/0,
    save/1,
    get/1,
    set/2,
    data_dir/0,
    config_path/0
]).

%% Get the data directory path
data_dir() ->
    Home = os:getenv("HOME"),
    filename:join([Home, ".phitodo"]).

%% Get the config file path
config_path() ->
    filename:join([data_dir(), "config.toml"]).

%% Load configuration from file
load() ->
    ensure_data_dir(),
    Path = config_path(),
    case filelib:is_file(Path) of
        true ->
            case tomerl:read_file(Path) of
                {ok, TomlMap} ->
                    parse_config(TomlMap);
                {error, _Reason} ->
                    default_config()
            end;
        false ->
            default_config()
    end.

%% Save configuration to file
save(Config) ->
    ensure_data_dir(),
    Path = config_path(),
    Content = config_to_toml(Config),
    file:write_file(Path, Content).

%% Get a specific config value
get(Key) ->
    Config = load(),
    case Key of
        github_token -> Config#config.github_token;
        github_allowed_repos -> Config#config.github_allowed_repos;
        toggl_token -> Config#config.toggl_token;
        toggl_hidden_projects -> Config#config.toggl_hidden_projects;
        show_completed_count -> Config#config.show_completed_count;
        data_dir -> Config#config.data_dir;
        _ -> undefined
    end.

%% Set a specific config value
set(Key, Value) ->
    Config = load(),
    NewConfig = case Key of
        github_token -> Config#config{github_token = Value};
        github_allowed_repos -> Config#config{github_allowed_repos = Value};
        toggl_token -> Config#config{toggl_token = Value};
        toggl_hidden_projects -> Config#config{toggl_hidden_projects = Value};
        show_completed_count -> Config#config{show_completed_count = Value};
        _ -> Config
    end,
    save(NewConfig),
    NewConfig.

%% Internal functions

ensure_data_dir() ->
    Dir = data_dir(),
    case filelib:is_dir(Dir) of
        false -> file:make_dir(Dir);
        true -> ok
    end.

default_config() ->
    #config{
        github_token = undefined,
        github_allowed_repos = [],
        toggl_token = undefined,
        toggl_hidden_projects = [],
        show_completed_count = 50,
        data_dir = list_to_binary(data_dir())
    }.

parse_config(TomlMap) ->
    GitHub = maps:get(<<"github">>, TomlMap, #{}),
    Toggl = maps:get(<<"toggl">>, TomlMap, #{}),
    UI = maps:get(<<"ui">>, TomlMap, #{}),

    #config{
        github_token = maps:get(<<"token">>, GitHub, undefined),
        github_allowed_repos = maps:get(<<"allowed_repos">>, GitHub, []),
        toggl_token = maps:get(<<"token">>, Toggl, undefined),
        toggl_hidden_projects = maps:get(<<"hidden_project_names">>, Toggl, []),
        show_completed_count = maps:get(<<"show_completed_count">>, UI, 50),
        data_dir = list_to_binary(data_dir())
    }.

config_to_toml(Config) ->
    Lines = [
        <<"[github]">>,
        format_token(<<"token">>, Config#config.github_token),
        format_list(<<"allowed_repos">>, Config#config.github_allowed_repos),
        <<"">>,
        <<"[toggl]">>,
        format_token(<<"token">>, Config#config.toggl_token),
        format_list(<<"hidden_project_names">>, Config#config.toggl_hidden_projects),
        <<"">>,
        <<"[ui]">>,
        iolist_to_binary([<<"show_completed_count = ">>,
                          integer_to_binary(Config#config.show_completed_count)])
    ],
    iolist_to_binary(lists:join(<<"\n">>, [L || L <- Lines, L =/= skip])).

format_token(_Key, undefined) -> skip;
format_token(Key, Value) when is_binary(Value) ->
    iolist_to_binary([Key, <<" = \"">>, Value, <<"\"">>]).

format_list(_Key, []) -> skip;
format_list(Key, Values) ->
    Formatted = lists:map(fun(V) -> <<"\"", V/binary, "\"">> end, Values),
    iolist_to_binary([Key, <<" = [">>, lists:join(<<", ">>, Formatted), <<"]">>]).
