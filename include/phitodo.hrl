%% Record definitions for Phitodo

-record(task, {
    id :: binary(),                           % UUID
    title :: binary(),                        % Required
    notes = <<>> :: binary(),                 % Optional
    created_at :: binary(),                   % RFC3339
    updated_at :: binary(),                   % RFC3339
    due_date :: binary() | undefined,         % Optional RFC3339
    start_date :: binary() | undefined,       % Optional RFC3339
    completed_at :: binary() | undefined,     % Optional RFC3339
    project_id :: binary() | undefined,       % Optional reference to project
    section_id :: binary() | undefined,       % Optional reference to section
    parent_task_id :: binary() | undefined,   % Optional for subtasks
    priority = none :: none | low | medium | high,
    tags = [] :: [binary()],                  % Array of tag names
    status = inbox :: inbox | active | scheduled | completed | cancelled,
    repeat_rule :: binary() | undefined,      % Optional
    reminders = [] :: [map()],                % JSON array
    order_index :: integer(),                 % Timestamp-based ordering
    deleted = false :: boolean(),             % Soft delete flag
    kind :: task | bug | feature | chore | gh_issue | gh_pr | gh_review | undefined,
    size :: xs | s | m | l | undefined,       % Task size
    assignee :: binary() | undefined,         % Optional
    context_url :: binary() | undefined,      % Optional (GitHub issue URL)
    metadata = #{} :: map()                   % Arbitrary key-value pairs
}).

-record(project, {
    id :: binary(),                           % UUID
    name :: binary(),                         % Required
    description = <<>> :: binary(),           % Optional
    color :: binary() | undefined,            % Optional hex color
    icon :: binary() | undefined,             % Optional
    order_index :: integer(),                 % Timestamp-based ordering
    is_inbox = false :: boolean(),            % Special inbox project
    created_at :: binary(),                   % RFC3339
    updated_at :: binary(),                   % RFC3339
    deleted = false :: boolean()              % Soft delete flag
}).

-record(tag, {
    id :: binary(),                           % UUID
    name :: binary(),                         % Required
    color :: binary() | undefined,            % Optional hex color
    created_at :: binary(),                   % RFC3339
    updated_at :: binary(),                   % RFC3339
    deleted = false :: boolean()              % Soft delete flag
}).

-record(section, {
    id :: binary(),                           % UUID
    project_id :: binary(),                   % Required, foreign key to projects
    name :: binary(),                         % Required
    order_index :: integer(),                 % Timestamp-based ordering
    created_at :: binary(),                   % RFC3339
    updated_at :: binary(),                   % RFC3339
    deleted = false :: boolean()              % Soft delete flag
}).

-record(github_issue, {
    id :: integer(),                          % GitHub API ID
    number :: integer(),                      % Issue/PR number
    title :: binary(),                        % Issue/PR title
    html_url :: binary(),                     % github.com link
    repo :: binary(),                         % owner/repo
    is_pr = false :: boolean(),               % True if pull request
    is_review = false :: boolean()            % True if review requested
}).

-record(toggl_entry, {
    id :: integer(),                          % Unique entry ID
    description :: binary(),                  % Entry description
    duration :: integer(),                    % Seconds (negative = running)
    start :: binary(),                        % RFC3339 format
    stop :: binary() | undefined,             % RFC3339 format, undefined if running
    project_id :: integer() | undefined,      % Optional project ID
    project_name :: binary() | undefined      % Optional project name
}).

-record(config, {
    github_token :: binary() | undefined,
    github_allowed_repos = [] :: [binary()],
    toggl_token :: binary() | undefined,
    toggl_hidden_projects = [] :: [binary()],
    show_completed_count = 50 :: integer(),
    data_dir :: binary()
}).
