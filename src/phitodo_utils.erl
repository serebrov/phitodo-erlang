-module(phitodo_utils).

-export([
    now_rfc3339/0,
    format_date/1,
    format_datetime/1,
    parse_date/1,
    today/0,
    tomorrow/0,
    start_of_day/1,
    end_of_day/1,
    start_of_week/0,
    days_ago/1,
    format_duration/1,
    generate_uuid/0,
    order_index/0,
    binary_to_existing_atom_safe/1,
    to_binary/1
]).

%% Generate RFC3339 timestamp for now
now_rfc3339() ->
    {{Y, M, D}, {H, Min, S}} = calendar:universal_time(),
    list_to_binary(io_lib:format("~4..0B-~2..0B-~2..0BT~2..0B:~2..0B:~2..0BZ",
                                  [Y, M, D, H, Min, S])).

%% Format a date for display (YYYY-MM-DD from RFC3339)
format_date(undefined) -> <<"">>;
format_date(<<Y:4/binary, $-, M:2/binary, $-, D:2/binary, _/binary>>) ->
    <<Y/binary, "-", M/binary, "-", D/binary>>;
format_date(Bin) when is_binary(Bin) ->
    Bin.

%% Format datetime for display
format_datetime(undefined) -> <<"">>;
format_datetime(<<Y:4/binary, $-, M:2/binary, $-, D:2/binary, $T,
                  H:2/binary, $:, Min:2/binary, _/binary>>) ->
    <<Y/binary, "-", M/binary, "-", D/binary, " ", H/binary, ":", Min/binary>>;
format_datetime(Bin) when is_binary(Bin) ->
    Bin.

%% Parse a date string to RFC3339
parse_date(<<"today">>) ->
    {ok, today()};
parse_date(<<"tomorrow">>) ->
    {ok, tomorrow()};
parse_date(<<Y:4/binary, $-, M:2/binary, $-, D:2/binary>>) ->
    %% Already YYYY-MM-DD format, convert to RFC3339
    {ok, <<Y/binary, "-", M/binary, "-", D/binary, "T00:00:00Z">>};
parse_date(<<_:4/binary, $-, _:2/binary, $-, _:2/binary, _/binary>> = Full) ->
    %% Already RFC3339
    {ok, Full};
parse_date(_) ->
    {error, invalid_date}.

%% Get today's date as RFC3339
today() ->
    {{Y, M, D}, _} = calendar:universal_time(),
    list_to_binary(io_lib:format("~4..0B-~2..0B-~2..0BT00:00:00Z", [Y, M, D])).

%% Get tomorrow's date as RFC3339
tomorrow() ->
    Today = calendar:universal_time(),
    {Date, _} = Today,
    Tomorrow = calendar:gregorian_days_to_date(
                 calendar:date_to_gregorian_days(Date) + 1),
    {Y, M, D} = Tomorrow,
    list_to_binary(io_lib:format("~4..0B-~2..0B-~2..0BT00:00:00Z", [Y, M, D])).

%% Get start of day for a date
start_of_day(<<Y:4/binary, $-, M:2/binary, $-, D:2/binary, _/binary>>) ->
    <<Y/binary, "-", M/binary, "-", D/binary, "T00:00:00Z">>;
start_of_day(Date) ->
    Date.

%% Get end of day for a date
end_of_day(<<Y:4/binary, $-, M:2/binary, $-, D:2/binary, _/binary>>) ->
    <<Y/binary, "-", M/binary, "-", D/binary, "T23:59:59Z">>;
end_of_day(Date) ->
    Date.

%% Get start of current week (Monday)
start_of_week() ->
    {Date, _} = calendar:universal_time(),
    DayOfWeek = calendar:day_of_the_week(Date),
    DaysToSubtract = DayOfWeek - 1,
    MondayDays = calendar:date_to_gregorian_days(Date) - DaysToSubtract,
    {MY, MM, MD} = calendar:gregorian_days_to_date(MondayDays),
    list_to_binary(io_lib:format("~4..0B-~2..0B-~2..0BT00:00:00Z", [MY, MM, MD])).

%% Get date N days ago
days_ago(N) ->
    {Date, _} = calendar:universal_time(),
    PastDays = calendar:date_to_gregorian_days(Date) - N,
    {PY, PM, PD} = calendar:gregorian_days_to_date(PastDays),
    list_to_binary(io_lib:format("~4..0B-~2..0B-~2..0BT00:00:00Z", [PY, PM, PD])).

%% Format duration in seconds to human readable
format_duration(Seconds) when Seconds < 0 ->
    <<"running">>;
format_duration(Seconds) ->
    Hours = Seconds div 3600,
    Minutes = (Seconds rem 3600) div 60,
    if
        Hours > 0 ->
            list_to_binary(io_lib:format("~Bh ~Bm", [Hours, Minutes]));
        true ->
            list_to_binary(io_lib:format("~Bm", [Minutes]))
    end.

%% Generate a new UUID
generate_uuid() ->
    list_to_binary(uuid:uuid_to_string(uuid:get_v4())).

%% Generate an order index (millisecond timestamp)
order_index() ->
    {MegaSecs, Secs, MicroSecs} = os:timestamp(),
    MegaSecs * 1000000000 + Secs * 1000 + MicroSecs div 1000.

%% Safely convert binary to existing atom
binary_to_existing_atom_safe(Bin) ->
    try
        binary_to_existing_atom(Bin, utf8)
    catch
        error:badarg -> undefined
    end.

%% Convert various types to binary
to_binary(Bin) when is_binary(Bin) -> Bin;
to_binary(List) when is_list(List) -> list_to_binary(List);
to_binary(Atom) when is_atom(Atom) -> atom_to_binary(Atom, utf8);
to_binary(Int) when is_integer(Int) -> integer_to_binary(Int);
to_binary(Float) when is_float(Float) -> float_to_binary(Float).
