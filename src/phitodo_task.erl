-module(phitodo_task).

-include("phitodo.hrl").

-export([
    create/1,
    create/2,
    complete/1,
    uncomplete/1,
    toggle/1,
    update/2,
    delete/1,
    %% Filters
    filter_inbox/1,
    filter_today/1,
    filter_upcoming/1,
    filter_anytime/1,
    filter_completed/1,
    %% GitHub imports
    from_github_issue/1,
    from_github_pr/1,
    from_github_review/1
]).

%% Create a new task with just a title
create(Title) when is_binary(Title) ->
    create(Title, #{}).

%% Create a new task with title and options
create(Title, Opts) when is_binary(Title), is_map(Opts) ->
    Task = #task{
        title = Title,
        notes = maps:get(notes, Opts, <<>>),
        due_date = maps:get(due_date, Opts, undefined),
        priority = maps:get(priority, Opts, none),
        kind = maps:get(kind, Opts, task),
        status = maps:get(status, Opts, inbox),
        context_url = maps:get(context_url, Opts, undefined),
        metadata = maps:get(metadata, Opts, #{})
    },
    phitodo_repo:save_task(Task).

%% Mark a task as completed
complete(TaskId) when is_binary(TaskId) ->
    case phitodo_repo:get_task(TaskId) of
        {ok, Task} ->
            Now = phitodo_utils:now_rfc3339(),
            Task1 = Task#task{
                status = completed,
                completed_at = Now
            },
            phitodo_repo:save_task(Task1);
        Error ->
            Error
    end.

%% Mark a completed task as incomplete
uncomplete(TaskId) when is_binary(TaskId) ->
    case phitodo_repo:get_task(TaskId) of
        {ok, Task} ->
            Task1 = Task#task{
                status = inbox,
                completed_at = undefined
            },
            phitodo_repo:save_task(Task1);
        Error ->
            Error
    end.

%% Toggle task completion status
toggle(TaskId) when is_binary(TaskId) ->
    case phitodo_repo:get_task(TaskId) of
        {ok, #task{status = completed} = Task} ->
            uncomplete(Task#task.id);
        {ok, Task} ->
            complete(Task#task.id);
        Error ->
            Error
    end.

%% Update task fields
update(TaskId, Updates) when is_binary(TaskId), is_map(Updates) ->
    case phitodo_repo:get_task(TaskId) of
        {ok, Task} ->
            Task1 = apply_updates(Task, Updates),
            phitodo_repo:save_task(Task1);
        Error ->
            Error
    end.

apply_updates(Task, Updates) ->
    Task1 = case maps:get(title, Updates, undefined) of
        undefined -> Task;
        Title -> Task#task{title = Title}
    end,
    Task2 = case maps:get(notes, Updates, undefined) of
        undefined -> Task1;
        Notes -> Task1#task{notes = Notes}
    end,
    Task3 = case maps:get(due_date, Updates, undefined) of
        undefined -> Task2;
        DueDate -> Task2#task{due_date = DueDate}
    end,
    Task4 = case maps:get(priority, Updates, undefined) of
        undefined -> Task3;
        Priority -> Task3#task{priority = Priority}
    end,
    Task5 = case maps:get(kind, Updates, undefined) of
        undefined -> Task4;
        Kind -> Task4#task{kind = Kind}
    end,
    Task6 = case maps:get(status, Updates, undefined) of
        undefined -> Task5;
        Status -> Task5#task{status = Status}
    end,
    Task6.

%% Delete a task (soft delete)
delete(TaskId) when is_binary(TaskId) ->
    phitodo_repo:delete_task(TaskId).

%% ============================================================================
%% Filters
%% ============================================================================

%% Get inbox tasks (status = inbox)
filter_inbox(Tasks) ->
    [T || T <- Tasks, T#task.status =:= inbox].

%% Get today's tasks (due today or no due date but active status)
filter_today(Tasks) ->
    Today = phitodo_utils:today(),
    TodayDate = binary:part(Today, 0, 10), % YYYY-MM-DD
    [T || T <- Tasks,
          T#task.status =/= completed,
          T#task.status =/= cancelled,
          is_due_today(T, TodayDate)].

is_due_today(#task{due_date = undefined}, _) -> false;
is_due_today(#task{due_date = DueDate}, TodayDate) ->
    binary:part(DueDate, 0, 10) =:= TodayDate.

%% Get upcoming tasks (due in the future)
filter_upcoming(Tasks) ->
    Today = phitodo_utils:today(),
    [T || T <- Tasks,
          T#task.status =/= completed,
          T#task.status =/= cancelled,
          is_upcoming(T, Today)].

is_upcoming(#task{due_date = undefined}, _) -> false;
is_upcoming(#task{due_date = DueDate}, Today) ->
    DueDate > Today.

%% Get anytime tasks (active, no due date)
filter_anytime(Tasks) ->
    [T || T <- Tasks,
          T#task.status =:= active orelse T#task.status =:= inbox,
          T#task.due_date =:= undefined].

%% Get completed tasks
filter_completed(Tasks) ->
    [T || T <- Tasks, T#task.status =:= completed].

%% ============================================================================
%% GitHub imports
%% ============================================================================

%% Create a task from a GitHub issue
from_github_issue(#github_issue{} = Issue) ->
    Title = iolist_to_binary([<<"[">>, Issue#github_issue.repo, <<"] ">>,
                              Issue#github_issue.title]),
    Metadata = #{
        <<"github_id">> => integer_to_binary(Issue#github_issue.id),
        <<"github_number">> => integer_to_binary(Issue#github_issue.number),
        <<"github_repo">> => Issue#github_issue.repo
    },
    create(Title, #{
        kind => gh_issue,
        context_url => Issue#github_issue.html_url,
        metadata => Metadata
    }).

%% Create a task from a GitHub PR
from_github_pr(#github_issue{} = Issue) ->
    Title = iolist_to_binary([<<"[">>, Issue#github_issue.repo, <<"] PR: ">>,
                              Issue#github_issue.title]),
    Metadata = #{
        <<"github_id">> => integer_to_binary(Issue#github_issue.id),
        <<"github_number">> => integer_to_binary(Issue#github_issue.number),
        <<"github_repo">> => Issue#github_issue.repo
    },
    create(Title, #{
        kind => gh_pr,
        context_url => Issue#github_issue.html_url,
        metadata => Metadata
    }).

%% Create a task from a GitHub review request
from_github_review(#github_issue{} = Issue) ->
    Title = iolist_to_binary([<<"[">>, Issue#github_issue.repo, <<"] Review: ">>,
                              Issue#github_issue.title]),
    Metadata = #{
        <<"github_id">> => integer_to_binary(Issue#github_issue.id),
        <<"github_number">> => integer_to_binary(Issue#github_issue.number),
        <<"github_repo">> => Issue#github_issue.repo
    },
    create(Title, #{
        kind => gh_review,
        priority => high,
        context_url => Issue#github_issue.html_url,
        metadata => Metadata
    }).
