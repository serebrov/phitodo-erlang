-module(phitodo_cli).

-include("phitodo.hrl").

-export([
    start/0,
    main/1
]).

%% Entry point for escript
main(_Args) ->
    ok = ensure_started([crypto, ssl, inets, esqlite, jsx, uuid, tomerl]),
    case phitodo_repo:init() of
        ok ->
            start();
        {error, Reason} ->
            io:format("Failed to initialize database: ~p~n", [Reason]),
            halt(1)
    end.

ensure_started([]) -> ok;
ensure_started([App | Rest]) ->
    case application:ensure_all_started(App) of
        {ok, _} -> ensure_started(Rest);
        {error, {already_started, _}} -> ensure_started(Rest);
        {error, Reason} -> {error, Reason}
    end.

%% Start the REPL
start() ->
    ok = ensure_started([crypto, ssl, inets, esqlite, jsx, uuid, tomerl]),
    case phitodo_repo:init() of
        ok ->
            io:format("~nPhitodo - Task Management~n"),
            io:format("Type 'help' for available commands.~n~n"),
            loop();
        {error, Reason} ->
            io:format("Failed to initialize database: ~p~n", [Reason]),
            halt(1)
    end.

loop() ->
    case io:get_line("phitodo> ") of
        eof ->
            io:format("~nGoodbye!~n"),
            ok;
        {error, _} ->
            io:format("~nGoodbye!~n"),
            ok;
        Line ->
            Input = string:trim(Line),
            case handle_command(Input) of
                quit ->
                    io:format("Goodbye!~n"),
                    ok;
                _ ->
                    loop()
            end
    end.

handle_command("") -> ok;
handle_command("quit") -> quit;
handle_command("exit") -> quit;
handle_command("q") -> quit;

handle_command("help") ->
    print_help();

handle_command("list") ->
    cmd_list("inbox");
handle_command("list " ++ View) ->
    cmd_list(string:trim(View));

handle_command("add " ++ Title) ->
    cmd_add(string:trim(Title));

handle_command("done " ++ IdStr) ->
    cmd_done(string:trim(IdStr));

handle_command("undone " ++ IdStr) ->
    cmd_undone(string:trim(IdStr));

handle_command("delete " ++ IdStr) ->
    cmd_delete(string:trim(IdStr));

handle_command("edit " ++ Rest) ->
    cmd_edit(string:trim(Rest));

handle_command("github") ->
    cmd_github();
handle_command("github import") ->
    cmd_github_import_all();
handle_command("github import " ++ IdStr) ->
    cmd_github_import(string:trim(IdStr));
handle_command("github refresh") ->
    cmd_github();

handle_command("toggl") ->
    cmd_toggl("today");
handle_command("toggl " ++ Range) ->
    cmd_toggl(string:trim(Range));

handle_command("standup") ->
    cmd_standup();

handle_command("config") ->
    cmd_config_show();
handle_command("config github " ++ Token) ->
    cmd_config_set(github_token, string:trim(Token));
handle_command("config toggl " ++ Token) ->
    cmd_config_set(toggl_token, string:trim(Token));

handle_command("export " ++ FilePath) ->
    cmd_export(string:trim(FilePath));
handle_command("import " ++ FilePath) ->
    cmd_import(string:trim(FilePath));

handle_command(Unknown) ->
    io:format("Unknown command: ~s~n", [Unknown]),
    io:format("Type 'help' for available commands.~n"),
    ok.

%% ============================================================================
%% Commands
%% ============================================================================

print_help() ->
    io:format("
Commands:
  list [inbox|today|upcoming|anytime|done]  - List tasks
  add <title>                               - Add task to inbox
  done <id>                                 - Mark task complete
  undone <id>                               - Mark task incomplete
  delete <id>                               - Delete task
  edit <id> [field] [value]                 - Edit task
    title <text>                            - Set title
    due <date>                              - Set due date (today, tomorrow, YYYY-MM-DD)
    priority <p>                            - Set priority (none, low, medium, high)
    kind <k>                                - Set kind (task, bug, feature, chore)

  github                                    - Show GitHub items
  github import                             - Import all GitHub items as tasks
  github import <id>                        - Import specific GitHub item

  toggl [today|week|7days]                  - Show time entries

  standup                                   - Generate standup report

  config                                    - Show current configuration
  config github <token>                     - Set GitHub token
  config toggl <token>                      - Set Toggl token

  export <file>                             - Export data to JSON
  import <file>                             - Import data from JSON

  help                                      - Show this help
  quit                                      - Exit application
~n"),
    ok.

cmd_list(View) ->
    case phitodo_repo:get_all_tasks() of
        {ok, AllTasks} ->
            Tasks = filter_by_view(View, AllTasks),
            print_tasks(View, Tasks);
        {error, Reason} ->
            io:format("Error: ~p~n", [Reason])
    end,
    %% Store the current task list for ID lookup
    ok.

filter_by_view("inbox", Tasks) -> phitodo_task:filter_inbox(Tasks);
filter_by_view("today", Tasks) -> phitodo_task:filter_today(Tasks);
filter_by_view("upcoming", Tasks) -> phitodo_task:filter_upcoming(Tasks);
filter_by_view("anytime", Tasks) -> phitodo_task:filter_anytime(Tasks);
filter_by_view("done", Tasks) -> phitodo_task:filter_completed(Tasks);
filter_by_view(_, Tasks) -> Tasks.

print_tasks(View, []) ->
    ViewName = string:to_upper(View),
    io:format("~s (0 tasks)~n", [ViewName]);
print_tasks(View, Tasks) ->
    ViewName = string:to_upper(View),
    io:format("~s (~B tasks)~n", [ViewName, length(Tasks)]),
    lists:foldl(fun(Task, Idx) ->
        print_task(Idx, Task),
        Idx + 1
    end, 1, Tasks),
    %% Store mapping for commands
    store_task_mapping(Tasks),
    ok.

print_task(Idx, #task{} = T) ->
    Checkbox = case T#task.status of
        completed -> "[x]";
        _ -> "[ ]"
    end,
    Priority = case T#task.priority of
        high -> " !!";
        medium -> " !";
        _ -> ""
    end,
    Kind = format_kind(T#task.kind),
    DueDate = case T#task.due_date of
        undefined -> "";
        Date -> " (due: " ++ binary_to_list(phitodo_utils:format_date(Date)) ++ ")"
    end,
    io:format("  ~B. ~s ~s~s~s~s~n",
              [Idx, Checkbox, binary_to_list(T#task.title), Kind, DueDate, Priority]).

format_kind(undefined) -> "";
format_kind(task) -> "";
format_kind(gh_issue) -> " [gh:issue]";
format_kind(gh_pr) -> " [gh:pr]";
format_kind(gh_review) -> " [gh:review]";
format_kind(Kind) -> " [" ++ atom_to_list(Kind) ++ "]".

cmd_add("") ->
    io:format("Usage: add <title>~n");
cmd_add(Title) ->
    TitleBin = list_to_binary(Title),
    case phitodo_task:create(TitleBin) of
        {ok, Task} ->
            io:format("Created task: ~s~n", [Task#task.title]);
        {error, Reason} ->
            io:format("Error: ~p~n", [Reason])
    end.

cmd_done(IdStr) ->
    case get_task_by_index(IdStr) of
        {ok, Task} ->
            case phitodo_task:complete(Task#task.id) of
                {ok, _} ->
                    io:format("Marked complete: ~s~n", [Task#task.title]);
                {error, Reason} ->
                    io:format("Error: ~p~n", [Reason])
            end;
        {error, Msg} ->
            io:format("~s~n", [Msg])
    end.

cmd_undone(IdStr) ->
    case get_task_by_index(IdStr) of
        {ok, Task} ->
            case phitodo_task:uncomplete(Task#task.id) of
                {ok, _} ->
                    io:format("Marked incomplete: ~s~n", [Task#task.title]);
                {error, Reason} ->
                    io:format("Error: ~p~n", [Reason])
            end;
        {error, Msg} ->
            io:format("~s~n", [Msg])
    end.

cmd_delete(IdStr) ->
    case get_task_by_index(IdStr) of
        {ok, Task} ->
            case phitodo_task:delete(Task#task.id) of
                {ok, _} ->
                    io:format("Deleted: ~s~n", [Task#task.title]);
                {error, Reason} ->
                    io:format("Error: ~p~n", [Reason])
            end;
        {error, Msg} ->
            io:format("~s~n", [Msg])
    end.

cmd_edit(Rest) ->
    case string:split(Rest, " ", leading) of
        [IdStr] ->
            %% Interactive edit mode
            cmd_edit_interactive(IdStr);
        [IdStr, FieldAndValue] ->
            cmd_edit_field(IdStr, FieldAndValue);
        _ ->
            io:format("Usage: edit <id> [field] [value]~n")
    end.

cmd_edit_interactive(IdStr) ->
    case get_task_by_index(IdStr) of
        {ok, Task} ->
            io:format("Editing: ~s~n", [Task#task.title]),
            io:format("Enter field and value (e.g., 'title New title') or 'done':~n"),
            edit_loop(Task);
        {error, Msg} ->
            io:format("~s~n", [Msg])
    end.

edit_loop(Task) ->
    case io:get_line("edit> ") of
        eof -> ok;
        {error, _} -> ok;
        Line ->
            Input = string:trim(Line),
            case Input of
                "done" ->
                    io:format("Done editing.~n"),
                    ok;
                "" ->
                    edit_loop(Task);
                _ ->
                    case apply_edit(Task, Input) of
                        {ok, NewTask} ->
                            io:format("Updated.~n"),
                            edit_loop(NewTask);
                        {error, Msg} ->
                            io:format("Error: ~s~n", [Msg]),
                            edit_loop(Task)
                    end
            end
    end.

cmd_edit_field(IdStr, FieldAndValue) ->
    case get_task_by_index(IdStr) of
        {ok, Task} ->
            case apply_edit(Task, FieldAndValue) of
                {ok, _} ->
                    io:format("Updated: ~s~n", [Task#task.title]);
                {error, Msg} ->
                    io:format("Error: ~s~n", [Msg])
            end;
        {error, Msg} ->
            io:format("~s~n", [Msg])
    end.

apply_edit(Task, Input) ->
    case string:split(Input, " ", leading) of
        ["title", Value] when Value =/= "" ->
            phitodo_task:update(Task#task.id, #{title => list_to_binary(Value)});
        ["due", Value] ->
            case phitodo_utils:parse_date(list_to_binary(Value)) of
                {ok, Date} ->
                    phitodo_task:update(Task#task.id, #{due_date => Date});
                {error, _} ->
                    {error, "Invalid date format. Use: today, tomorrow, or YYYY-MM-DD"}
            end;
        ["priority", Value] ->
            case parse_priority(Value) of
                {ok, P} ->
                    phitodo_task:update(Task#task.id, #{priority => P});
                {error, _} ->
                    {error, "Invalid priority. Use: none, low, medium, high"}
            end;
        ["kind", Value] ->
            case parse_kind(Value) of
                {ok, K} ->
                    phitodo_task:update(Task#task.id, #{kind => K});
                {error, _} ->
                    {error, "Invalid kind. Use: task, bug, feature, chore"}
            end;
        _ ->
            {error, "Unknown field. Use: title, due, priority, kind"}
    end.

parse_priority("none") -> {ok, none};
parse_priority("low") -> {ok, low};
parse_priority("medium") -> {ok, medium};
parse_priority("high") -> {ok, high};
parse_priority(_) -> {error, invalid}.

parse_kind("task") -> {ok, task};
parse_kind("bug") -> {ok, bug};
parse_kind("feature") -> {ok, feature};
parse_kind("chore") -> {ok, chore};
parse_kind(_) -> {error, invalid}.

cmd_github() ->
    case phitodo_config:get(github_token) of
        undefined ->
            io:format("GitHub token not configured.~n"),
            io:format("Use: config github <token>~n");
        Token ->
            io:format("Fetching GitHub data...~n"),
            case phitodo_github:fetch_all(Token) of
                {ok, #{assigned := Assigned, reviews := Reviews, my_prs := MyPrs}} ->
                    io:format("~n"),
                    print_github_section("Assigned Issues", Assigned, 1),
                    NextIdx = length(Assigned) + 1,
                    print_github_section("Review Requested", Reviews, NextIdx),
                    NextIdx2 = NextIdx + length(Reviews),
                    print_github_section("My PRs", MyPrs, NextIdx2),
                    %% Store for import
                    store_github_items(Assigned ++ Reviews ++ MyPrs);
                {error, invalid_token} ->
                    io:format("Error: Invalid GitHub token.~n");
                {error, Reason} ->
                    io:format("Error: ~p~n", [Reason])
            end
    end.

print_github_section(Title, [], _StartIdx) ->
    io:format("~s (0)~n~n", [Title]);
print_github_section(Title, Items, StartIdx) ->
    io:format("~s (~B)~n", [Title, length(Items)]),
    lists:foldl(fun(Item, Idx) ->
        io:format("  ~B. #~B ~s~n      ~s~n",
                  [Idx, Item#github_issue.number,
                   binary_to_list(Item#github_issue.title),
                   binary_to_list(Item#github_issue.repo)]),
        Idx + 1
    end, StartIdx, Items),
    io:format("~n").

cmd_github_import_all() ->
    case get_github_items() of
        [] ->
            io:format("No GitHub items. Run 'github' first to fetch items.~n");
        Items ->
            lists:foreach(fun(Item) ->
                import_github_item(Item)
            end, Items),
            io:format("Imported ~B items.~n", [length(Items)])
    end.

cmd_github_import(IdStr) ->
    case get_github_item_by_index(IdStr) of
        {ok, Item} ->
            import_github_item(Item);
        {error, Msg} ->
            io:format("~s~n", [Msg])
    end.

import_github_item(#github_issue{is_review = true} = Item) ->
    case phitodo_task:from_github_review(Item) of
        {ok, Task} ->
            io:format("Imported: ~s~n", [Task#task.title]);
        {error, Reason} ->
            io:format("Error importing: ~p~n", [Reason])
    end;
import_github_item(#github_issue{is_pr = true} = Item) ->
    case phitodo_task:from_github_pr(Item) of
        {ok, Task} ->
            io:format("Imported: ~s~n", [Task#task.title]);
        {error, Reason} ->
            io:format("Error importing: ~p~n", [Reason])
    end;
import_github_item(#github_issue{} = Item) ->
    case phitodo_task:from_github_issue(Item) of
        {ok, Task} ->
            io:format("Imported: ~s~n", [Task#task.title]);
        {error, Reason} ->
            io:format("Error importing: ~p~n", [Reason])
    end.

cmd_toggl(Range) ->
    case phitodo_config:get(toggl_token) of
        undefined ->
            io:format("Toggl token not configured.~n"),
            io:format("Use: config toggl <token>~n");
        Token ->
            io:format("Fetching Toggl data...~n"),
            Result = case Range of
                "today" -> phitodo_toggl:fetch_entries_today(Token);
                "week" -> phitodo_toggl:fetch_entries_week(Token);
                "7days" -> phitodo_toggl:fetch_entries_days(Token, 7);
                _ -> phitodo_toggl:fetch_entries_today(Token)
            end,
            case Result of
                {ok, Entries} ->
                    io:format("~n"),
                    print_toggl_entries(Entries);
                {error, invalid_token} ->
                    io:format("Error: Invalid Toggl token.~n");
                {error, Reason} ->
                    io:format("Error: ~p~n", [Reason])
            end
    end.

print_toggl_entries([]) ->
    io:format("No time entries found.~n");
print_toggl_entries(Entries) ->
    ByProject = phitodo_toggl:group_by_project(Entries),
    TotalDuration = phitodo_toggl:total_duration(Entries),

    maps:foreach(fun(ProjectName, ProjectEntries) ->
        ProjectDuration = phitodo_toggl:total_duration(ProjectEntries),
        io:format("~s (~s)~n", [binary_to_list(ProjectName),
                                 binary_to_list(phitodo_utils:format_duration(ProjectDuration))]),
        lists:foreach(fun(Entry) ->
            io:format("  - ~s (~s)~n",
                      [binary_to_list(Entry#toggl_entry.description),
                       binary_to_list(phitodo_utils:format_duration(Entry#toggl_entry.duration))])
        end, ProjectEntries)
    end, ByProject),

    io:format("~nTotal: ~s~n", [binary_to_list(phitodo_utils:format_duration(TotalDuration))]).

cmd_standup() ->
    %% Get yesterday's completed tasks and today's tasks
    case phitodo_repo:get_all_tasks() of
        {ok, AllTasks} ->
            Yesterday = phitodo_utils:days_ago(1),
            YesterdayDate = binary:part(Yesterday, 0, 10),

            %% Tasks completed yesterday
            CompletedYesterday = [T || T <- AllTasks,
                                        T#task.completed_at =/= undefined,
                                        binary:part(T#task.completed_at, 0, 10) =:= YesterdayDate],

            %% Tasks for today
            TodayTasks = phitodo_task:filter_today(AllTasks),
            InboxTasks = phitodo_task:filter_inbox(AllTasks),

            io:format("~n=== STANDUP REPORT ===~n~n"),

            io:format("YESTERDAY:~n"),
            case CompletedYesterday of
                [] -> io:format("  (no completed tasks)~n");
                _ ->
                    lists:foreach(fun(T) ->
                        io:format("  - ~s~n", [binary_to_list(T#task.title)])
                    end, CompletedYesterday)
            end,

            io:format("~nTODAY:~n"),
            AllToday = TodayTasks ++ InboxTasks,
            case AllToday of
                [] -> io:format("  (no tasks scheduled)~n");
                _ ->
                    lists:foreach(fun(T) ->
                        io:format("  - ~s~n", [binary_to_list(T#task.title)])
                    end, lists:sublist(AllToday, 10))
            end,

            %% Include Toggl data if available
            case phitodo_config:get(toggl_token) of
                undefined -> ok;
                Token ->
                    case phitodo_toggl:fetch_entries_days(Token, 1) of
                        {ok, Entries} when Entries =/= [] ->
                            io:format("~nTIME LOGGED YESTERDAY:~n"),
                            TotalDuration = phitodo_toggl:total_duration(Entries),
                            io:format("  Total: ~s~n",
                                      [binary_to_list(phitodo_utils:format_duration(TotalDuration))]);
                        _ -> ok
                    end
            end,

            io:format("~n");
        {error, Reason} ->
            io:format("Error: ~p~n", [Reason])
    end.

cmd_config_show() ->
    Config = phitodo_config:load(),
    io:format("~nConfiguration:~n"),
    io:format("  Data directory: ~s~n", [binary_to_list(Config#config.data_dir)]),
    io:format("  GitHub token: ~s~n", [mask_token(Config#config.github_token)]),
    io:format("  Toggl token: ~s~n", [mask_token(Config#config.toggl_token)]),
    io:format("  Show completed: ~B~n", [Config#config.show_completed_count]),
    io:format("~n").

mask_token(undefined) -> "(not set)";
mask_token(<<>>) -> "(not set)";
mask_token(Token) when is_binary(Token), byte_size(Token) > 8 ->
    Prefix = binary:part(Token, 0, 4),
    binary_to_list(<<Prefix/binary, "...">>);
mask_token(_) -> "(set)".

cmd_config_set(Key, Value) ->
    ValueBin = list_to_binary(Value),
    phitodo_config:set(Key, ValueBin),
    io:format("Configuration updated.~n").

cmd_export(FilePath) ->
    case phitodo_export:export_to_file(FilePath) of
        {ok, _} ->
            io:format("Exported to: ~s~n", [FilePath]);
        {error, Reason} ->
            io:format("Error: ~p~n", [Reason])
    end.

cmd_import(FilePath) ->
    case phitodo_export:import_from_file(FilePath) of
        {ok, #{tasks := T, projects := P, tags := Tg}} ->
            io:format("Imported: ~B tasks, ~B projects, ~B tags~n", [T, P, Tg]);
        {error, Reason} ->
            io:format("Error: ~p~n", [Reason])
    end.

%% ============================================================================
%% Task/GitHub item storage for ID lookup
%% ============================================================================

store_task_mapping(Tasks) ->
    put(current_tasks, Tasks).

get_task_by_index(IdStr) ->
    try
        Idx = list_to_integer(IdStr),
        Tasks = get(current_tasks),
        if
            Tasks =:= undefined ->
                {error, "No tasks loaded. Run 'list' first."};
            Idx < 1 orelse Idx > length(Tasks) ->
                {error, "Invalid task number."};
            true ->
                {ok, lists:nth(Idx, Tasks)}
        end
    catch
        _:_ ->
            {error, "Invalid task number."}
    end.

store_github_items(Items) ->
    put(github_items, Items).

get_github_items() ->
    case get(github_items) of
        undefined -> [];
        Items -> Items
    end.

get_github_item_by_index(IdStr) ->
    try
        Idx = list_to_integer(IdStr),
        Items = get_github_items(),
        if
            Items =:= [] ->
                {error, "No GitHub items. Run 'github' first."};
            Idx < 1 orelse Idx > length(Items) ->
                {error, "Invalid item number."};
            true ->
                {ok, lists:nth(Idx, Items)}
        end
    catch
        _:_ ->
            {error, "Invalid item number."}
    end.
