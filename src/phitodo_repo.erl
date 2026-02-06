-module(phitodo_repo).

-include("phitodo.hrl").

-export([
    init/0,
    close/0,
    %% Tasks
    get_all_tasks/0,
    get_task/1,
    save_task/1,
    delete_task/1,
    %% Projects
    get_all_projects/0,
    get_project/1,
    save_project/1,
    delete_project/1,
    %% Tags
    get_all_tags/0,
    get_tag/1,
    save_tag/1,
    delete_tag/1
]).

-define(DB_NAME, phitodo_db).

%% Initialize the database
init() ->
    DbPath = filename:join([phitodo_config:data_dir(), "data.db"]),
    phitodo_config:load(), % Ensure data dir exists
    case esqlite3:open(DbPath) of
        {ok, Db} ->
            register(?DB_NAME, spawn(fun() -> db_loop(Db) end)),
            run_migrations(),
            ok;
        {error, Reason} ->
            {error, Reason}
    end.

%% Close the database
close() ->
    call_db(close).

%% Database process loop
db_loop(Db) ->
    receive
        {From, {query, Sql, Params}} ->
            Result = try
                Rows = esqlite3:q(Db, Sql, Params),
                {ok, Rows}
            catch
                _:Error -> {error, Error}
            end,
            From ! {db_result, Result},
            db_loop(Db);
        {From, {exec, Sql}} ->
            Result = try
                esqlite3:exec(Db, Sql),
                ok
            catch
                _:Error -> {error, Error}
            end,
            From ! {db_result, Result},
            db_loop(Db);
        {From, close} ->
            esqlite3:close(Db),
            From ! {db_result, ok};
        _ ->
            db_loop(Db)
    end.

call_db(Msg) ->
    ?DB_NAME ! {self(), Msg},
    receive
        {db_result, Result} -> Result
    after 5000 ->
        {error, timeout}
    end.

query(Sql, Params) ->
    call_db({query, Sql, Params}).

exec(Sql) ->
    call_db({exec, Sql}).

%% Run database migrations
run_migrations() ->
    exec("
        CREATE TABLE IF NOT EXISTS tasks (
            id TEXT PRIMARY KEY,
            title TEXT NOT NULL,
            notes TEXT,
            created_at TEXT NOT NULL,
            updated_at TEXT NOT NULL,
            due_date TEXT,
            start_date TEXT,
            completed_at TEXT,
            project_id TEXT,
            section_id TEXT,
            parent_task_id TEXT,
            priority TEXT NOT NULL DEFAULT 'none',
            tags TEXT NOT NULL DEFAULT '[]',
            status TEXT NOT NULL DEFAULT 'inbox',
            repeat_rule TEXT,
            reminders TEXT NOT NULL DEFAULT '[]',
            order_index INTEGER NOT NULL,
            deleted INTEGER NOT NULL DEFAULT 0,
            kind TEXT,
            size TEXT,
            assignee TEXT,
            context_url TEXT,
            metadata TEXT
        )
    "),
    exec("CREATE INDEX IF NOT EXISTS idx_tasks_status ON tasks(status)"),
    exec("CREATE INDEX IF NOT EXISTS idx_tasks_project_id ON tasks(project_id)"),
    exec("CREATE INDEX IF NOT EXISTS idx_tasks_due_date ON tasks(due_date)"),

    exec("
        CREATE TABLE IF NOT EXISTS projects (
            id TEXT PRIMARY KEY,
            name TEXT NOT NULL,
            description TEXT,
            color TEXT,
            icon TEXT,
            order_index INTEGER NOT NULL,
            is_inbox INTEGER NOT NULL DEFAULT 0,
            created_at TEXT NOT NULL,
            updated_at TEXT NOT NULL,
            deleted INTEGER NOT NULL DEFAULT 0
        )
    "),

    exec("
        CREATE TABLE IF NOT EXISTS tags (
            id TEXT PRIMARY KEY,
            name TEXT NOT NULL,
            color TEXT,
            created_at TEXT NOT NULL,
            updated_at TEXT NOT NULL,
            deleted INTEGER NOT NULL DEFAULT 0
        )
    "),

    exec("
        CREATE TABLE IF NOT EXISTS sections (
            id TEXT PRIMARY KEY,
            project_id TEXT NOT NULL,
            name TEXT NOT NULL,
            order_index INTEGER NOT NULL,
            created_at TEXT NOT NULL,
            updated_at TEXT NOT NULL,
            deleted INTEGER NOT NULL DEFAULT 0,
            FOREIGN KEY (project_id) REFERENCES projects(id)
        )
    "),
    exec("CREATE INDEX IF NOT EXISTS idx_sections_project_id ON sections(project_id)"),
    ok.

%% ============================================================================
%% Tasks
%% ============================================================================

get_all_tasks() ->
    Sql = "SELECT * FROM tasks WHERE deleted = 0 ORDER BY order_index ASC",
    case query(Sql, []) of
        {ok, Rows} -> {ok, [row_to_task(R) || R <- Rows]};
        Error -> Error
    end.

get_task(Id) ->
    Sql = "SELECT * FROM tasks WHERE id = ?1 AND deleted = 0",
    case query(Sql, [Id]) of
        {ok, [Row]} -> {ok, row_to_task(Row)};
        {ok, []} -> {error, not_found};
        Error -> Error
    end.

save_task(Task) ->
    Now = phitodo_utils:now_rfc3339(),
    Task1 = case Task#task.id of
        undefined ->
            Task#task{
                id = phitodo_utils:generate_uuid(),
                created_at = Now,
                updated_at = Now,
                order_index = phitodo_utils:order_index()
            };
        _ ->
            Task#task{updated_at = Now}
    end,
    Sql = "INSERT OR REPLACE INTO tasks (
        id, title, notes, created_at, updated_at, due_date, start_date,
        completed_at, project_id, section_id, parent_task_id, priority,
        tags, status, repeat_rule, reminders, order_index, deleted,
        kind, size, assignee, context_url, metadata
    ) VALUES (
        ?1, ?2, ?3, ?4, ?5, ?6, ?7, ?8, ?9, ?10, ?11, ?12, ?13, ?14,
        ?15, ?16, ?17, ?18, ?19, ?20, ?21, ?22, ?23
    )",
    Params = [
        Task1#task.id,
        Task1#task.title,
        Task1#task.notes,
        Task1#task.created_at,
        Task1#task.updated_at,
        Task1#task.due_date,
        Task1#task.start_date,
        Task1#task.completed_at,
        Task1#task.project_id,
        Task1#task.section_id,
        Task1#task.parent_task_id,
        atom_to_binary(Task1#task.priority, utf8),
        jsx:encode(Task1#task.tags),
        atom_to_binary(Task1#task.status, utf8),
        Task1#task.repeat_rule,
        jsx:encode(Task1#task.reminders),
        Task1#task.order_index,
        bool_to_int(Task1#task.deleted),
        atom_to_binary_or_null(Task1#task.kind),
        atom_to_binary_or_null(Task1#task.size),
        Task1#task.assignee,
        Task1#task.context_url,
        jsx:encode(Task1#task.metadata)
    ],
    case query(Sql, Params) of
        {ok, _} -> {ok, Task1};
        Error -> Error
    end.

delete_task(Id) ->
    Sql = "UPDATE tasks SET deleted = 1, updated_at = ?2 WHERE id = ?1",
    query(Sql, [Id, phitodo_utils:now_rfc3339()]).

%% ============================================================================
%% Projects
%% ============================================================================

get_all_projects() ->
    Sql = "SELECT * FROM projects WHERE deleted = 0 ORDER BY order_index ASC",
    case query(Sql, []) of
        {ok, Rows} -> {ok, [row_to_project(R) || R <- Rows]};
        Error -> Error
    end.

get_project(Id) ->
    Sql = "SELECT * FROM projects WHERE id = ?1 AND deleted = 0",
    case query(Sql, [Id]) of
        {ok, [Row]} -> {ok, row_to_project(Row)};
        {ok, []} -> {error, not_found};
        Error -> Error
    end.

save_project(Project) ->
    Now = phitodo_utils:now_rfc3339(),
    Project1 = case Project#project.id of
        undefined ->
            Project#project{
                id = phitodo_utils:generate_uuid(),
                created_at = Now,
                updated_at = Now,
                order_index = phitodo_utils:order_index()
            };
        _ ->
            Project#project{updated_at = Now}
    end,
    Sql = "INSERT OR REPLACE INTO projects (
        id, name, description, color, icon, order_index, is_inbox,
        created_at, updated_at, deleted
    ) VALUES (?1, ?2, ?3, ?4, ?5, ?6, ?7, ?8, ?9, ?10)",
    Params = [
        Project1#project.id,
        Project1#project.name,
        Project1#project.description,
        Project1#project.color,
        Project1#project.icon,
        Project1#project.order_index,
        bool_to_int(Project1#project.is_inbox),
        Project1#project.created_at,
        Project1#project.updated_at,
        bool_to_int(Project1#project.deleted)
    ],
    case query(Sql, Params) of
        {ok, _} -> {ok, Project1};
        Error -> Error
    end.

delete_project(Id) ->
    Sql = "UPDATE projects SET deleted = 1, updated_at = ?2 WHERE id = ?1",
    query(Sql, [Id, phitodo_utils:now_rfc3339()]).

%% ============================================================================
%% Tags
%% ============================================================================

get_all_tags() ->
    Sql = "SELECT * FROM tags WHERE deleted = 0 ORDER BY name ASC",
    case query(Sql, []) of
        {ok, Rows} -> {ok, [row_to_tag(R) || R <- Rows]};
        Error -> Error
    end.

get_tag(Id) ->
    Sql = "SELECT * FROM tags WHERE id = ?1 AND deleted = 0",
    case query(Sql, [Id]) of
        {ok, [Row]} -> {ok, row_to_tag(Row)};
        {ok, []} -> {error, not_found};
        Error -> Error
    end.

save_tag(Tag) ->
    Now = phitodo_utils:now_rfc3339(),
    Tag1 = case Tag#tag.id of
        undefined ->
            Tag#tag{
                id = phitodo_utils:generate_uuid(),
                created_at = Now,
                updated_at = Now
            };
        _ ->
            Tag#tag{updated_at = Now}
    end,
    Sql = "INSERT OR REPLACE INTO tags (
        id, name, color, created_at, updated_at, deleted
    ) VALUES (?1, ?2, ?3, ?4, ?5, ?6)",
    Params = [
        Tag1#tag.id,
        Tag1#tag.name,
        Tag1#tag.color,
        Tag1#tag.created_at,
        Tag1#tag.updated_at,
        bool_to_int(Tag1#tag.deleted)
    ],
    case query(Sql, Params) of
        {ok, _} -> {ok, Tag1};
        Error -> Error
    end.

delete_tag(Id) ->
    Sql = "UPDATE tags SET deleted = 1, updated_at = ?2 WHERE id = ?1",
    query(Sql, [Id, phitodo_utils:now_rfc3339()]).

%% ============================================================================
%% Helpers
%% ============================================================================

row_to_task(Row) when is_list(Row) ->
    row_to_task(list_to_tuple(Row));
row_to_task({Id, Title, Notes, CreatedAt, UpdatedAt, DueDate, StartDate,
             CompletedAt, ProjectId, SectionId, ParentTaskId, Priority,
             TagsJson, Status, RepeatRule, RemindersJson, OrderIndex, Deleted,
             Kind, Size, Assignee, ContextUrl, MetadataJson}) ->
    #task{
        id = Id,
        title = Title,
        notes = null_to_empty(Notes),
        created_at = CreatedAt,
        updated_at = UpdatedAt,
        due_date = null_to_undefined(DueDate),
        start_date = null_to_undefined(StartDate),
        completed_at = null_to_undefined(CompletedAt),
        project_id = null_to_undefined(ProjectId),
        section_id = null_to_undefined(SectionId),
        parent_task_id = null_to_undefined(ParentTaskId),
        priority = binary_to_atom_safe(Priority, none),
        tags = decode_json_list(TagsJson),
        status = binary_to_atom_safe(Status, inbox),
        repeat_rule = null_to_undefined(RepeatRule),
        reminders = decode_json_list(RemindersJson),
        order_index = OrderIndex,
        deleted = int_to_bool(Deleted),
        kind = binary_to_kind(Kind),
        size = binary_to_atom_safe(Size, undefined),
        assignee = null_to_undefined(Assignee),
        context_url = null_to_undefined(ContextUrl),
        metadata = decode_json_map(MetadataJson)
    }.

row_to_project(Row) when is_list(Row) ->
    row_to_project(list_to_tuple(Row));
row_to_project({Id, Name, Description, Color, Icon, OrderIndex, IsInbox,
                CreatedAt, UpdatedAt, Deleted}) ->
    #project{
        id = Id,
        name = Name,
        description = null_to_empty(Description),
        color = null_to_undefined(Color),
        icon = null_to_undefined(Icon),
        order_index = OrderIndex,
        is_inbox = int_to_bool(IsInbox),
        created_at = CreatedAt,
        updated_at = UpdatedAt,
        deleted = int_to_bool(Deleted)
    }.

row_to_tag(Row) when is_list(Row) ->
    row_to_tag(list_to_tuple(Row));
row_to_tag({Id, Name, Color, CreatedAt, UpdatedAt, Deleted}) ->
    #tag{
        id = Id,
        name = Name,
        color = null_to_undefined(Color),
        created_at = CreatedAt,
        updated_at = UpdatedAt,
        deleted = int_to_bool(Deleted)
    }.

bool_to_int(true) -> 1;
bool_to_int(false) -> 0.

int_to_bool(1) -> true;
int_to_bool(0) -> false;
int_to_bool(_) -> false.

null_to_undefined(null) -> undefined;
null_to_undefined(Value) -> Value.

null_to_empty(null) -> <<>>;
null_to_empty(Value) -> Value.

atom_to_binary_or_null(undefined) -> null;
atom_to_binary_or_null(Atom) -> atom_to_binary(Atom, utf8).

binary_to_atom_safe(null, Default) -> Default;
binary_to_atom_safe(undefined, Default) -> Default;
binary_to_atom_safe(Bin, Default) when is_binary(Bin) ->
    try binary_to_existing_atom(Bin, utf8)
    catch error:badarg ->
        try binary_to_atom(Bin, utf8)
        catch _:_ -> Default
        end
    end;
binary_to_atom_safe(_, Default) -> Default.

binary_to_kind(null) -> undefined;
binary_to_kind(undefined) -> undefined;
binary_to_kind(<<"gh:issue">>) -> gh_issue;
binary_to_kind(<<"gh:pr">>) -> gh_pr;
binary_to_kind(<<"gh:review">>) -> gh_review;
binary_to_kind(Bin) when is_binary(Bin) ->
    binary_to_atom_safe(Bin, task);
binary_to_kind(_) -> undefined.

decode_json_list(null) -> [];
decode_json_list(undefined) -> [];
decode_json_list(<<>>) -> [];
decode_json_list(Json) when is_binary(Json) ->
    try jsx:decode(Json, [return_maps])
    catch _:_ -> []
    end.

decode_json_map(null) -> #{};
decode_json_map(undefined) -> #{};
decode_json_map(<<>>) -> #{};
decode_json_map(Json) when is_binary(Json) ->
    try jsx:decode(Json, [return_maps])
    catch _:_ -> #{}
    end.
