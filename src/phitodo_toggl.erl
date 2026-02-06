-module(phitodo_toggl).

-include("phitodo.hrl").

-export([
    fetch_entries/3,
    fetch_entries_today/1,
    fetch_entries_week/1,
    fetch_entries_days/2,
    fetch_projects/1,
    group_by_project/1,
    total_duration/1
]).

-define(BASE_URL, "https://api.track.toggl.com/api/v9").
-define(TIMEOUT, 15000).

%% Fetch time entries for today
fetch_entries_today(Token) ->
    Today = phitodo_utils:today(),
    Tomorrow = phitodo_utils:tomorrow(),
    fetch_entries(Token, Today, Tomorrow).

%% Fetch time entries for current week
fetch_entries_week(Token) ->
    StartOfWeek = phitodo_utils:start_of_week(),
    Tomorrow = phitodo_utils:tomorrow(),
    fetch_entries(Token, StartOfWeek, Tomorrow).

%% Fetch time entries for last N days
fetch_entries_days(Token, Days) ->
    Start = phitodo_utils:days_ago(Days),
    Tomorrow = phitodo_utils:tomorrow(),
    fetch_entries(Token, Start, Tomorrow).

%% Fetch time entries for a date range
fetch_entries(Token, StartDate, EndDate) when is_binary(Token) ->
    %% Format dates for API (YYYY-MM-DD)
    StartStr = format_date_for_api(StartDate),
    EndStr = format_date_for_api(EndDate),

    Url = ?BASE_URL ++ "/me/time_entries?start_date=" ++ StartStr ++ "&end_date=" ++ EndStr ++ "&meta=true",

    case http_get(Url, Token) of
        {ok, Body} when is_list(Body) ->
            Entries = parse_entries(Body),
            %% Enrich with project names if needed
            EnrichedEntries = enrich_project_names(Entries, Token),
            {ok, EnrichedEntries};
        {ok, #{<<"items">> := Items}} when is_list(Items) ->
            Entries = parse_entries(Items),
            EnrichedEntries = enrich_project_names(Entries, Token),
            {ok, EnrichedEntries};
        {ok, _} ->
            {ok, []};
        Error ->
            Error
    end.

%% Fetch all projects
fetch_projects(Token) when is_binary(Token) ->
    Url = ?BASE_URL ++ "/me/projects",
    case http_get(Url, Token) of
        {ok, Body} when is_list(Body) ->
            Projects = [{maps:get(<<"id">>, P, 0), maps:get(<<"name">>, P, <<"No project">>)}
                        || P <- Body, is_map(P)],
            {ok, maps:from_list(Projects)};
        {ok, _} ->
            {ok, #{}};
        Error ->
            Error
    end.

%% Group entries by project
group_by_project(Entries) ->
    lists:foldl(fun(Entry, Acc) ->
        ProjectName = case Entry#toggl_entry.project_name of
            undefined -> <<"No project">>;
            Name -> Name
        end,
        Existing = maps:get(ProjectName, Acc, []),
        maps:put(ProjectName, [Entry | Existing], Acc)
    end, #{}, Entries).

%% Calculate total duration
total_duration(Entries) ->
    lists:foldl(fun(Entry, Acc) ->
        Duration = Entry#toggl_entry.duration,
        if Duration > 0 -> Acc + Duration;
           true -> Acc
        end
    end, 0, Entries).

%% Internal functions

format_date_for_api(<<Y:4/binary, $-, M:2/binary, $-, D:2/binary, _/binary>>) ->
    binary_to_list(<<Y/binary, "-", M/binary, "-", D/binary>>);
format_date_for_api(Date) when is_binary(Date) ->
    binary_to_list(Date).

http_get(Url, Token) ->
    %% Basic auth: token:api_token
    Auth = base64:encode_to_string(binary_to_list(Token) ++ ":api_token"),
    Headers = [
        {"Authorization", "Basic " ++ Auth},
        {"Content-Type", "application/json"}
    ],
    case httpc:request(get, {Url, Headers}, [{timeout, ?TIMEOUT}], [{body_format, binary}]) of
        {ok, {{_, 200, _}, _, Body}} ->
            {ok, jsx:decode(Body, [return_maps])};
        {ok, {{_, 402, _}, _, _}} ->
            {error, request_limit};
        {ok, {{_, 403, _}, _, _}} ->
            {error, invalid_token};
        {ok, {{_, StatusCode, _}, _, _}} ->
            {error, {http_error, StatusCode}};
        {error, Reason} ->
            {error, Reason}
    end.

parse_entries(Items) when is_list(Items) ->
    [parse_entry(Item) || Item <- Items, is_map(Item)];
parse_entries(_) ->
    [].

parse_entry(Item) ->
    #toggl_entry{
        id = maps:get(<<"id">>, Item, 0),
        description = case maps:get(<<"description">>, Item, <<>>) of
            <<>> -> <<"No description">>;
            null -> <<"No description">>;
            Desc -> Desc
        end,
        duration = maps:get(<<"duration">>, Item, 0),
        start = maps:get(<<"start">>, Item, <<>>),
        stop = maps:get(<<"stop">>, Item, undefined),
        project_id = get_project_id(Item),
        project_name = maps:get(<<"project_name">>, Item, undefined)
    }.

get_project_id(Item) ->
    case maps:get(<<"project_id">>, Item, undefined) of
        undefined -> maps:get(<<"pid">>, Item, undefined);
        Id -> Id
    end.

enrich_project_names(Entries, Token) ->
    %% Check if any entries need project names
    NeedsEnrichment = lists:any(fun(E) ->
        E#toggl_entry.project_id =/= undefined andalso
        E#toggl_entry.project_name =:= undefined
    end, Entries),

    case NeedsEnrichment of
        false ->
            Entries;
        true ->
            case fetch_projects(Token) of
                {ok, ProjectMap} ->
                    [enrich_entry(E, ProjectMap) || E <- Entries];
                _ ->
                    Entries
            end
    end.

enrich_entry(#toggl_entry{project_id = undefined} = E, _) ->
    E;
enrich_entry(#toggl_entry{project_name = Name} = E, _) when Name =/= undefined ->
    E;
enrich_entry(#toggl_entry{project_id = Id} = E, ProjectMap) ->
    Name = maps:get(Id, ProjectMap, <<"No project">>),
    E#toggl_entry{project_name = Name}.
