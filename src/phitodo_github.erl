-module(phitodo_github).

-include("phitodo.hrl").

-export([
    fetch_assigned/1,
    fetch_review_requests/1,
    fetch_my_prs/1,
    fetch_all/1
]).

-define(BASE_URL, "https://api.github.com").
-define(TIMEOUT, 15000).

%% Fetch all GitHub items (assigned issues, review requests, my PRs)
fetch_all(Token) when is_binary(Token) ->
    %% Fetch all three in parallel
    Self = self(),
    Ref1 = make_ref(),
    Ref2 = make_ref(),
    Ref3 = make_ref(),

    spawn(fun() -> Self ! {Ref1, fetch_assigned(Token)} end),
    spawn(fun() -> Self ! {Ref2, fetch_review_requests(Token)} end),
    spawn(fun() -> Self ! {Ref3, fetch_my_prs(Token)} end),

    Assigned = receive {Ref1, R1} -> R1 after ?TIMEOUT -> {error, timeout} end,
    Reviews = receive {Ref2, R2} -> R2 after ?TIMEOUT -> {error, timeout} end,
    MyPrs = receive {Ref3, R3} -> R3 after ?TIMEOUT -> {error, timeout} end,

    case {Assigned, Reviews, MyPrs} of
        {{ok, A}, {ok, R}, {ok, P}} ->
            {ok, #{
                assigned => A,
                reviews => R,
                my_prs => P
            }};
        {{error, E}, _, _} -> {error, E};
        {_, {error, E}, _} -> {error, E};
        {_, _, {error, E}} -> {error, E}
    end.

%% Fetch issues assigned to the user
fetch_assigned(Token) when is_binary(Token) ->
    Url = ?BASE_URL ++ "/issues?filter=assigned&state=open&per_page=100",
    case http_get(Url, Token) of
        {ok, Body} ->
            Issues = parse_issues(Body, false, false),
            {ok, Issues};
        Error ->
            Error
    end.

%% Fetch PRs where review is requested
fetch_review_requests(Token) when is_binary(Token) ->
    Url = ?BASE_URL ++ "/search/issues?q=review-requested:@me+is:open+is:pr&per_page=100",
    case http_get(Url, Token) of
        {ok, Body} ->
            Items = maps:get(<<"items">>, Body, []),
            Issues = parse_issues(Items, true, true),
            {ok, Issues};
        Error ->
            Error
    end.

%% Fetch user's open PRs
fetch_my_prs(Token) when is_binary(Token) ->
    Url = ?BASE_URL ++ "/search/issues?q=author:@me+is:open+is:pr&per_page=100",
    case http_get(Url, Token) of
        {ok, Body} ->
            Items = maps:get(<<"items">>, Body, []),
            Issues = parse_issues(Items, true, false),
            {ok, Issues};
        Error ->
            Error
    end.

%% Internal functions

http_get(Url, Token) ->
    Headers = [
        {"Authorization", "token " ++ binary_to_list(Token)},
        {"Accept", "application/vnd.github.v3+json"},
        {"User-Agent", "phitodo-erlang/0.1"}
    ],
    case httpc:request(get, {Url, Headers}, [{timeout, ?TIMEOUT}], [{body_format, binary}]) of
        {ok, {{_, 200, _}, _, Body}} ->
            {ok, jsx:decode(Body, [return_maps])};
        {ok, {{_, 401, _}, _, _}} ->
            {error, invalid_token};
        {ok, {{_, 403, _}, _, _}} ->
            {error, forbidden};
        {ok, {{_, StatusCode, _}, _, _}} ->
            {error, {http_error, StatusCode}};
        {error, Reason} ->
            {error, Reason}
    end.

parse_issues(Items, IsPr, IsReview) when is_list(Items) ->
    [parse_issue(Item, IsPr, IsReview) || Item <- Items];
parse_issues(_, _, _) ->
    [].

parse_issue(Item, IsPr, IsReview) when is_map(Item) ->
    %% Determine if it's a PR (presence of pull_request field)
    ActualIsPr = IsPr orelse maps:is_key(<<"pull_request">>, Item),

    %% Extract repo name from various sources
    Repo = extract_repo(Item),

    #github_issue{
        id = maps:get(<<"id">>, Item, 0),
        number = maps:get(<<"number">>, Item, 0),
        title = maps:get(<<"title">>, Item, <<>>),
        html_url = maps:get(<<"html_url">>, Item, <<>>),
        repo = Repo,
        is_pr = ActualIsPr,
        is_review = IsReview
    }.

extract_repo(Item) ->
    %% Try repository.full_name first
    case maps:get(<<"repository">>, Item, undefined) of
        #{<<"full_name">> := FullName} ->
            FullName;
        _ ->
            %% Try repository_url
            case maps:get(<<"repository_url">>, Item, undefined) of
                undefined ->
                    %% Parse from html_url
                    extract_repo_from_url(maps:get(<<"html_url">>, Item, <<>>));
                RepoUrl ->
                    extract_repo_from_url(RepoUrl)
            end
    end.

extract_repo_from_url(Url) when is_binary(Url) ->
    %% URL formats:
    %% https://github.com/owner/repo/...
    %% https://api.github.com/repos/owner/repo
    case binary:split(Url, <<"/">>, [global]) of
        [<<"https:">>, <<>>, <<"github.com">>, Owner, Repo | _] ->
            <<Owner/binary, "/", Repo/binary>>;
        [<<"https:">>, <<>>, <<"api.github.com">>, <<"repos">>, Owner, Repo | _] ->
            <<Owner/binary, "/", Repo/binary>>;
        _ ->
            <<"unknown/repo">>
    end;
extract_repo_from_url(_) ->
    <<"unknown/repo">>.
