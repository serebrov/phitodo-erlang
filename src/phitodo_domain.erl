-module(phitodo_domain).

%% Re-export record definitions through accessor functions
%% This module provides a clean API for working with domain records

-include("phitodo.hrl").

-export([
    %% Task accessors
    task_id/1,
    task_title/1,
    task_notes/1,
    task_status/1,
    task_priority/1,
    task_due_date/1,
    task_kind/1,
    task_is_completed/1,
    %% Project accessors
    project_id/1,
    project_name/1,
    project_is_inbox/1,
    %% Tag accessors
    tag_id/1,
    tag_name/1,
    %% Constructors
    new_task/1,
    new_project/1,
    new_tag/1
]).

%% Task accessors
task_id(#task{id = Id}) -> Id.
task_title(#task{title = Title}) -> Title.
task_notes(#task{notes = Notes}) -> Notes.
task_status(#task{status = Status}) -> Status.
task_priority(#task{priority = Priority}) -> Priority.
task_due_date(#task{due_date = DueDate}) -> DueDate.
task_kind(#task{kind = Kind}) -> Kind.
task_is_completed(#task{status = completed}) -> true;
task_is_completed(#task{}) -> false.

%% Project accessors
project_id(#project{id = Id}) -> Id.
project_name(#project{name = Name}) -> Name.
project_is_inbox(#project{is_inbox = IsInbox}) -> IsInbox.

%% Tag accessors
tag_id(#tag{id = Id}) -> Id.
tag_name(#tag{name = Name}) -> Name.

%% Constructors
new_task(Title) when is_binary(Title) ->
    #task{title = Title}.

new_project(Name) when is_binary(Name) ->
    #project{name = Name}.

new_tag(Name) when is_binary(Name) ->
    #tag{name = Name}.
