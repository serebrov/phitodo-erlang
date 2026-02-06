-module(phitodo_app).
-behaviour(application).

-export([start/2, stop/1]).

start(_StartType, _StartArgs) ->
    % Ensure required applications are started
    ok = ensure_started([crypto, ssl, inets]),

    % Initialize the repository (database)
    case phitodo_repo:init() of
        ok ->
            % Start the CLI
            phitodo_cli:start(),
            {ok, self()};
        {error, Reason} ->
            io:format("Failed to initialize database: ~p~n", [Reason]),
            {error, Reason}
    end.

stop(_State) ->
    phitodo_repo:close(),
    ok.

ensure_started([]) ->
    ok;
ensure_started([App | Rest]) ->
    case application:ensure_all_started(App) of
        {ok, _} -> ensure_started(Rest);
        {error, {already_started, _}} -> ensure_started(Rest);
        {error, Reason} -> {error, Reason}
    end.
