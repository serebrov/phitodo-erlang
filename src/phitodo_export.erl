-module(phitodo_export).

-include("phitodo.hrl").

-export([
    export_to_file/1,
    import_from_file/1
]).

%% Export all data to a JSON file
export_to_file(FilePath) ->
    case gather_data() of
        {ok, Data} ->
            Json = jsx:encode(Data, [{indent, 2}]),
            case file:write_file(FilePath, Json) of
                ok -> {ok, FilePath};
                Error -> Error
            end;
        Error ->
            Error
    end.

%% Import data from a JSON file
import_from_file(FilePath) ->
    case file:read_file(FilePath) of
        {ok, Binary} ->
            case jsx:decode(Binary, [return_maps]) of
                Data when is_map(Data) ->
                    import_data(Data);
                _ ->
                    {error, invalid_json}
            end;
        Error ->
            Error
    end.

%% Internal functions

gather_data() ->
    case phitodo_repo:get_all_tasks() of
        {ok, Tasks} ->
            case phitodo_repo:get_all_projects() of
                {ok, Projects} ->
                    case phitodo_repo:get_all_tags() of
                        {ok, Tags} ->
                            Data = #{
                                <<"version">> => <<"1.0">>,
                                <<"exported_at">> => phitodo_utils:now_rfc3339(),
                                <<"tasks">> => [task_to_map(T) || T <- Tasks],
                                <<"projects">> => [project_to_map(P) || P <- Projects],
                                <<"tags">> => [tag_to_map(Tg) || Tg <- Tags]
                            },
                            {ok, Data};
                        Error -> Error
                    end;
                Error -> Error
            end;
        Error -> Error
    end.

task_to_map(#task{} = T) ->
    M = #{
        <<"id">> => T#task.id,
        <<"title">> => T#task.title,
        <<"notes">> => T#task.notes,
        <<"created_at">> => T#task.created_at,
        <<"updated_at">> => T#task.updated_at,
        <<"priority">> => atom_to_binary(T#task.priority, utf8),
        <<"tags">> => T#task.tags,
        <<"status">> => atom_to_binary(T#task.status, utf8),
        <<"order_index">> => T#task.order_index,
        <<"deleted">> => T#task.deleted,
        <<"metadata">> => T#task.metadata
    },
    M1 = add_if_defined(M, <<"due_date">>, T#task.due_date),
    M2 = add_if_defined(M1, <<"start_date">>, T#task.start_date),
    M3 = add_if_defined(M2, <<"completed_at">>, T#task.completed_at),
    M4 = add_if_defined(M3, <<"project_id">>, T#task.project_id),
    M5 = add_if_defined(M4, <<"section_id">>, T#task.section_id),
    M6 = add_if_defined(M5, <<"parent_task_id">>, T#task.parent_task_id),
    M7 = add_if_defined(M6, <<"repeat_rule">>, T#task.repeat_rule),
    M8 = add_if_defined(M7, <<"kind">>, atom_or_undefined(T#task.kind)),
    M9 = add_if_defined(M8, <<"size">>, atom_or_undefined(T#task.size)),
    M10 = add_if_defined(M9, <<"assignee">>, T#task.assignee),
    add_if_defined(M10, <<"context_url">>, T#task.context_url).

project_to_map(#project{} = P) ->
    M = #{
        <<"id">> => P#project.id,
        <<"name">> => P#project.name,
        <<"description">> => P#project.description,
        <<"order_index">> => P#project.order_index,
        <<"is_inbox">> => P#project.is_inbox,
        <<"created_at">> => P#project.created_at,
        <<"updated_at">> => P#project.updated_at,
        <<"deleted">> => P#project.deleted
    },
    M1 = add_if_defined(M, <<"color">>, P#project.color),
    add_if_defined(M1, <<"icon">>, P#project.icon).

tag_to_map(#tag{} = T) ->
    M = #{
        <<"id">> => T#tag.id,
        <<"name">> => T#tag.name,
        <<"created_at">> => T#tag.created_at,
        <<"updated_at">> => T#tag.updated_at,
        <<"deleted">> => T#tag.deleted
    },
    add_if_defined(M, <<"color">>, T#tag.color).

add_if_defined(Map, _Key, undefined) -> Map;
add_if_defined(Map, Key, Value) -> maps:put(Key, Value, Map).

atom_or_undefined(undefined) -> undefined;
atom_or_undefined(Atom) -> atom_to_binary(Atom, utf8).

import_data(Data) ->
    %% Import projects first
    Projects = maps:get(<<"projects">>, Data, []),
    lists:foreach(fun(P) ->
        Project = map_to_project(P),
        phitodo_repo:save_project(Project)
    end, Projects),

    %% Import tags
    Tags = maps:get(<<"tags">>, Data, []),
    lists:foreach(fun(T) ->
        Tag = map_to_tag(T),
        phitodo_repo:save_tag(Tag)
    end, Tags),

    %% Import tasks
    Tasks = maps:get(<<"tasks">>, Data, []),
    lists:foreach(fun(T) ->
        Task = map_to_task(T),
        phitodo_repo:save_task(Task)
    end, Tasks),

    {ok, #{
        tasks => length(Tasks),
        projects => length(Projects),
        tags => length(Tags)
    }}.

map_to_task(M) when is_map(M) ->
    #task{
        id = maps:get(<<"id">>, M),
        title = maps:get(<<"title">>, M),
        notes = maps:get(<<"notes">>, M, <<>>),
        created_at = maps:get(<<"created_at">>, M),
        updated_at = maps:get(<<"updated_at">>, M),
        due_date = maps:get(<<"due_date">>, M, undefined),
        start_date = maps:get(<<"start_date">>, M, undefined),
        completed_at = maps:get(<<"completed_at">>, M, undefined),
        project_id = maps:get(<<"project_id">>, M, undefined),
        section_id = maps:get(<<"section_id">>, M, undefined),
        parent_task_id = maps:get(<<"parent_task_id">>, M, undefined),
        priority = binary_to_atom_safe(maps:get(<<"priority">>, M, <<"none">>)),
        tags = maps:get(<<"tags">>, M, []),
        status = binary_to_atom_safe(maps:get(<<"status">>, M, <<"inbox">>)),
        repeat_rule = maps:get(<<"repeat_rule">>, M, undefined),
        reminders = maps:get(<<"reminders">>, M, []),
        order_index = maps:get(<<"order_index">>, M, phitodo_utils:order_index()),
        deleted = maps:get(<<"deleted">>, M, false),
        kind = binary_to_kind(maps:get(<<"kind">>, M, undefined)),
        size = binary_to_atom_safe(maps:get(<<"size">>, M, undefined)),
        assignee = maps:get(<<"assignee">>, M, undefined),
        context_url = maps:get(<<"context_url">>, M, undefined),
        metadata = maps:get(<<"metadata">>, M, #{})
    }.

map_to_project(M) when is_map(M) ->
    #project{
        id = maps:get(<<"id">>, M),
        name = maps:get(<<"name">>, M),
        description = maps:get(<<"description">>, M, <<>>),
        color = maps:get(<<"color">>, M, undefined),
        icon = maps:get(<<"icon">>, M, undefined),
        order_index = maps:get(<<"order_index">>, M, phitodo_utils:order_index()),
        is_inbox = maps:get(<<"is_inbox">>, M, false),
        created_at = maps:get(<<"created_at">>, M),
        updated_at = maps:get(<<"updated_at">>, M),
        deleted = maps:get(<<"deleted">>, M, false)
    }.

map_to_tag(M) when is_map(M) ->
    #tag{
        id = maps:get(<<"id">>, M),
        name = maps:get(<<"name">>, M),
        color = maps:get(<<"color">>, M, undefined),
        created_at = maps:get(<<"created_at">>, M),
        updated_at = maps:get(<<"updated_at">>, M),
        deleted = maps:get(<<"deleted">>, M, false)
    }.

binary_to_atom_safe(undefined) -> undefined;
binary_to_atom_safe(null) -> undefined;
binary_to_atom_safe(Bin) when is_binary(Bin) ->
    try binary_to_existing_atom(Bin, utf8)
    catch error:badarg ->
        try binary_to_atom(Bin, utf8)
        catch _:_ -> undefined
        end
    end;
binary_to_atom_safe(_) -> undefined.

binary_to_kind(undefined) -> undefined;
binary_to_kind(null) -> undefined;
binary_to_kind(<<"gh:issue">>) -> gh_issue;
binary_to_kind(<<"gh:pr">>) -> gh_pr;
binary_to_kind(<<"gh:review">>) -> gh_review;
binary_to_kind(Bin) when is_binary(Bin) ->
    binary_to_atom_safe(Bin);
binary_to_kind(_) -> undefined.
