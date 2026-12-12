# shellcheck shell=bash
# Reading and checking a project's .agent-queue/config.json. Sourced by bin/agent-queue and the kit's other scripts.
# The config is data: it is read with jq only, never sourced or evaluated, and nothing in it is executed here — the
# commands of `after_merge`, `worktree_setup` and `worktree_cleanup` are run by the agent of a task, one by one.
#
#   aq_clear_git_env             unset git's repository-location and pathspec variables (GIT_DIR, …) and GH_REPO: the
#                                directory decides, the kit's pathspecs mean what they say
#   aq_origin_repo <checkout>    owner/name of the checkout's origin on GitHub, from its URL
#   aq_find_main                 the main checkout of the repository the current directory belongs to (stdout); exit 1
#                                outside a git checkout, 2 for a bare repository or a git dir outside the main checkout
#   aq_config_check <file>       the config's problems, one per line («key: what is expected»); nothing when valid.
#                                A file that is not exactly one JSON value is one problem; a failing jq is an error
#   aq_config_warnings <file>    unknown keys, one per line (doctor shows them; they are not errors)
#   aq_projects <file>           the main checkouts listed in the projects file (comments, blanks and duplicates left out)
#   aq_config_resolve <main>     the config of main checkout <main> with defaults filled in, `~` expanded and `<main>`
#                                in commands replaced by the quoted path of <main>, as one JSON line; AGENT_QUEUE_CACHE_DIR
#                                overrides cache_dir. Unknown keys are warnings on stderr. Fails (message on stderr) when
#                                the file is missing or invalid. worktree_setup is in the line only when the file has it
#                                (null included): a missing key is no error of the config — the kit refuses the setup of
#                                a task's worktree without it (agent-queue worktree-setup), and doctor names it
#
# Keys, types and defaults: README.md, «Настройки проекта».

AQ_CONFIG_RELATIVE=.agent-queue/config.json

# An inherited GIT_DIR or GIT_WORK_TREE would make git ignore the current directory and pick another repository;
# GIT_*_PATHSPECS would change what the kit's pathspecs (:(top,literal,…), excludes) match; GH_REPO would point gh at
# another repository than the project's own.
aq_clear_git_env() {
    unset GIT_DIR GIT_WORK_TREE GIT_COMMON_DIR GIT_INDEX_FILE GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES \
        GIT_NAMESPACE GIT_PREFIX GIT_LITERAL_PATHSPECS GIT_GLOB_PATHSPECS GIT_NOGLOB_PATHSPECS GIT_ICASE_PATHSPECS GH_REPO
}

# aq_origin_repo <checkout>: owner/name of its origin on GitHub, read from the remote URL (git@github.com:o/n.git,
# ssh://git@github.com/o/n, https://github.com/o/n.git); status 1 when the URL is not one of those.
aq_origin_repo() {
    local url repo
    url="$(git -C "$1" remote get-url origin 2>/dev/null)" || return 1
    # Only a URL of GitHub itself: a local or relative path such as owner/name.git is not an identity.
    [[ "$url" =~ ^(git@github\.com:|ssh://git@github\.com/|https://github\.com/)([A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+)/?$ ]] || return 1
    repo="${BASH_REMATCH[2]%.git}"
    [[ "$repo" =~ ^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$ ]] || return 1
    printf '%s\n' "$repo"
}

# The main checkout is the parent of the git common dir, from wherever in a checkout of the clone this runs (a worktree
# included). The kit's own location never decides the project: an activated copy of the kit has no .git. Only the
# usual layout counts: this runs inside a working tree, and the parent of the common dir is itself the top of a working
# tree whose common dir is the same — so a bare repository, a separate git dir (even one named .git) or the inside of
# .git never passes some other directory off as the project.
aq_find_main() {
    local common inside main top main_common gitdir here
    inside="$(git rev-parse --is-inside-work-tree 2>/dev/null)" || return 1
    common="$(git rev-parse --path-format=absolute --git-common-dir 2>/dev/null)" || return 1
    [ "$inside" = true ] || return 2
    main="$(dirname "$common")"
    [ "$(basename "$common")" = .git ] || return 2
    # In the main working tree the git dir is the common dir, and its top is <main>; a checkout whose .git file points to
    # a git dir elsewhere (even one named .git) is not the main checkout of that directory's parent.
    gitdir="$(git rev-parse --path-format=absolute --git-dir 2>/dev/null)" || return 2
    here="$(git rev-parse --show-toplevel 2>/dev/null)" || return 2
    [ "$gitdir" != "$common" ] || [ "$here" = "$main" ] || return 2
    top="$(git -C "$main" rev-parse --show-toplevel 2>/dev/null)" || return 2
    main_common="$(git -C "$main" rev-parse --path-format=absolute --git-common-dir 2>/dev/null)" || return 2
    [ "$top" = "$main" ] && [ "$main_common" = "$common" ] || return 2
    printf '%s\n' "$main"
}

# jq definitions over one config value. `problems` yields one text per problem, nothing for a valid config; `unknown`
# one path per key the kit does not know.
AQ_CONFIG_JQ='
# Control characters are checked for every known string in control_problems.
def text: type == "string" and length > 0;
def path_text: text and (. == "~" or startswith("~/") or startswith("/"));
def opt($key; cond; $what): if has($key) | not then empty elif (.[$key] | cond) then empty else "\($key): \($what)" end;
def req($key; cond; $what): if has($key) and (.[$key] | cond) then empty else "\($key): \($what)" end;
# The other branch rules of git (check-ref-format) are checked in aq_config_check.
def branch: text and test("\\A[A-Za-z0-9][A-Za-z0-9._/-]*\\z");
# A cron field: *, a number or a range, each with an optional /step, as a comma-separated list.
def cron_field($min; $max):
    def num: test("\\A[0-9]+\\z") and (tonumber >= $min and tonumber <= $max);
    def span: if . == "*" then true
        elif test("-") then (split("-") | length == 2 and (.[0] | num) and (.[1] | num) and (.[0] | tonumber) <= (.[1] | tonumber))
        else num end;
    def item: split("/") as $p
        | if ($p | length) == 1 then $p[0] | span
          elif ($p | length) == 2 then ($p[0] | span) and ($p[1] | test("\\A[0-9]+\\z")) and ($p[1] | tonumber) >= 1
          else false end;
    split(",") | all(.[]; length > 0 and item);
def cron: text and (([splits("[ \\t]+")] | map(select(length > 0))) as $f
    | ($f | length) == 5 and ($f[0] | cron_field(0; 59)) and ($f[1] | cron_field(0; 23)) and ($f[2] | cron_field(1; 31))
        and ($f[3] | cron_field(1; 12)) and ($f[4] | cron_field(0; 7)));
def relpath: text and (startswith("/") | not) and (split("/") | index("..") | not);
def path_name: map(if type == "number" then "[\(.)]" else "." + . end) | join("") | ltrimstr(".");
def unknown_paths:
    def extra($known): keys_unsorted - $known;
    if type != "object" then empty
    else
        (extra(["version", "project", "repo", "base_branch", "cache_dir", "history_dirs", "tests", "data_rule",
            "worktree_setup", "worktree_cleanup", "rebase_ignore", "automation", "after_merge", "entry_rule", "worktree_dependencies", "autopilot",
            "plugin"])[] | [.]),
        (.tests | objects | extra(["full", "filtered", "recorder"])[] | ["tests", .]),
        (.worktree_setup | objects | extra(["run"])[] | ["worktree_setup", .]),
        (.worktree_cleanup | objects | extra(["run", "report_if", "hint"])[] | ["worktree_cleanup", .]),
        (.automation | objects | extra(["name", "trigger"])[] | ["automation", .]),
        (.autopilot | objects | extra(["app"])[] | ["autopilot", .]),
        (.autopilot | objects | .app | objects | extra(["setup", "up", "url", "down"])[] | ["autopilot", "app", .]),
        (.after_merge | arrays | to_entries[] | .key as $i | .value | objects
            | extra(["run", "note", "if_changed", "if_running"])[] | ["after_merge", $i, .]),
        (.plugin | objects | extra(["agent", "max_in_progress", "github_language", "queue"])[] | ["plugin", .])
    end;
# No NUL in any string of the file, unknown keys included (explode: jq 1.6 cannot search a string for NUL). Of the known
# values, texts and commands (data_rule, note, hint, the test and step commands) may span lines and hold tabs; the
# trigger may separate its fields with tabs; every name, path, branch or pattern is one line without control
# characters, as it goes into paths and pathspecs.
def control_problems:
    def multiline($p): ($p[-1] | IN("note", "hint")) or $p == ["data_rule"] or ($p[0:1] == ["tests"] and ($p[1] | IN("full", "filtered")))
        or $p == ["worktree_cleanup", "run"] or $p == ["worktree_setup", "run"] or ($p[0] == "after_merge" and ($p | length) == 4 and $p[2] == "run")
        or ($p[0:2] == ["autopilot", "app"] and ($p[2] | IN("setup", "up", "down")));
    def nul: any(explode[]; . == 0);
    if type != "object" then empty
    else
        (paths(type == "string") as $p | select(getpath($p) | nul) | "\($p | path_name): a NUL character is not allowed"),
        (reduce unknown_paths as $p (.; delpaths([$p]))
        | paths(type == "string") as $p | getpath($p) as $v | ($p | path_name) as $name
        | if ($v | nul) then empty
          elif multiline($p) then
            (if $v | test("[\u0001-\u0008\u000b-\u001f\u007f]") then "\($name): a control character other than a line break or tab is not allowed" else empty end)
          elif $p == ["automation", "trigger"] then
            (if $v | test("[\u0001-\u0008\u000a-\u001f\u007f]") then "\($name): a control character is not allowed" else empty end)
          elif $v | test("[\u0001-\u001f\u007f]") then "\($name): a line break or control character is not allowed"
          else empty end)
    end;
def step_problems($at):
    if type != "object" then "\($at): an object expected"
    elif has("run") and has("note") then "\($at): run or note, not both"
    elif has("run") then
        (if .run | type == "array" and length > 0 and all(.[]; text) then empty else "\($at).run: a non-empty list of commands expected" end),
        (if has("if_changed") | not then empty elif .if_changed | type == "array" and length > 0 and all(.[]; relpath) then empty
            else "\($at).if_changed: a non-empty list of paths in the repository expected" end),
        (if has("if_running") | not then empty elif .if_running | text and test("\\A[A-Za-z0-9][A-Za-z0-9_.-]*\\z") then empty
            else "\($at).if_running: a container name expected" end)
    elif has("note") then
        (if .note | text then empty else "\($at).note: a text expected" end),
        (if has("if_changed") | not then empty elif .if_changed | type == "array" and length > 0 and all(.[]; relpath) then empty
            else "\($at).if_changed: a non-empty list of paths in the repository expected" end),
        (if has("if_running") then "\($at).if_running: only for a step with run" else empty end)
    else "\($at): run or note expected" end;
def problems:
    if type != "object" then "not a JSON object"
    else
        req("version"; . == 1; "1 expected"),
        control_problems,
        req("project"; text and test("\\A[a-z0-9][a-z0-9-]*\\z"); "a name of [a-z0-9-] expected"),
        req("repo"; text and test("\\A[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+\\z"); "owner/name expected"),
        opt("base_branch"; branch; "a branch name expected"),
        opt("cache_dir"; path_text; "an absolute path or ~/… expected"),
        opt("history_dirs"; type == "array" and all(.[]; path_text); "a list of absolute paths or ~/… expected"),
        (if (.tests | type) != "object" then "tests: an object with full expected"
         else .tests
            | (if .full | text then empty else "tests.full: the full test command expected" end),
              (if has("filtered") | not then empty elif .filtered | text and contains("<Name>") then empty
                else "tests.filtered: a command with <Name> expected" end),
              (if has("recorder") | not then empty elif .recorder | relpath then empty
                else "tests.recorder: a path in the repository expected" end)
         end),
        req("data_rule"; text; "the rule on data that never goes to GitHub expected"),
        (if has("worktree_setup") | not then empty
         elif .worktree_setup == null then empty
         elif (.worktree_setup | type) != "object" then "worktree_setup: an object {\"run\": <the setup command of a task worktree>} or null (no setup) expected"
         elif .worktree_setup.run | text then empty
         else "worktree_setup.run: the setup command of a task worktree expected (null for the whole key: no setup)" end),
        (if has("worktree_cleanup") | not then empty
         elif (.worktree_cleanup | type) != "object" then "worktree_cleanup: an object with run expected"
         else .worktree_cleanup
            | (if .run | text then empty else "worktree_cleanup.run: a command expected" end),
              (if has("report_if") | not then empty
                elif .report_if | text and (. as $re | try ("" | test($re) | true) catch false) then empty
                else "worktree_cleanup.report_if: a regular expression expected" end),
              (if has("hint") | not then empty elif .hint | text then empty else "worktree_cleanup.hint: a text expected" end)
         end),
        opt("rebase_ignore"; type == "array" and all(.[]; relpath); "a list of paths in the repository expected"),
        (if (.automation | type) != "object" then "automation: an object with name and trigger expected"
         else .automation
            | (if .name | text then empty else "automation.name: a name expected" end),
              (if .trigger | cron then empty else "automation.trigger: a cron expression of 5 fields expected" end)
         end),
        (if has("after_merge") | not then empty
         elif (.after_merge | type) != "array" then "after_merge: a list of steps expected"
         else .after_merge | to_entries[] | .key as $i | .value | step_problems("after_merge[\($i)]") end),
        opt("entry_rule"; . == "boost" or . == "files"; "boost or files expected"),
        opt("worktree_dependencies"; . == "own" or . == "shared"; "own or shared expected"),
        (if has("autopilot") | not then empty
         elif (.autopilot | type) != "object" then "autopilot: an object expected (with app: the stand of the acceptance)"
         elif (.autopilot | has("app") | not) then empty
         elif (.autopilot.app | type) != "object" then "autopilot.app: an object {up, url, down} expected (setup optional)"
         else .autopilot.app
            | (if .up | text then empty else "autopilot.app.up: the command that starts the stand expected" end),
              (if .url | text and test("\\Ahttp://(127\\.0\\.0\\.1|localhost):[0-9]{1,5}(/[^\\s]*)?\\z") and (capture(":(?<p>[0-9]+)") | .p | tonumber | . >= 1 and . <= 65535)
                then empty else "autopilot.app.url: the address of the stand, http://127.0.0.1:<port> or http://localhost:<port> (a path may follow), expected" end),
              (if .down | text then empty else "autopilot.app.down: the command that stops the stand expected" end),
              (if has("setup") | not then empty elif .setup | text then empty else "autopilot.app.setup: a command expected" end)
         end),
        (if has("plugin") | not then empty
         elif (.plugin | type) != "object" then "plugin: an object expected (the settings of the Orca plugin Agent Queue)"
         else .plugin
            | (if has("agent") | not then empty elif .agent | text and test("\\A[a-z0-9][a-z0-9-]*\\z") then empty
                else "plugin.agent: the id of an Orca agent expected" end),
              (if has("max_in_progress") | not then empty
                elif .max_in_progress | . == null or (type == "number" and . == floor and . >= 1) then empty
                else "plugin.max_in_progress: a whole number from 1, or null (no limit), expected" end),
              (if has("github_language") | not then empty elif .github_language | IN("ru", "en") then empty
                else "plugin.github_language: ru or en expected" end),
              (if has("queue") | not then empty elif .queue == "plugin" then empty else "plugin.queue: plugin expected" end)
         end)
    end;
def unknown: unknown_paths | path_name;
'

# aq_projects <file>: the main checkouts of the projects file, one per line, each once (by its canonical path). A line
# whose first non-blank character is # is a comment, a blank line is skipped; anything else is a path, as written apart
# from surrounding blanks — a # inside a path is part of it.
aq_projects() {
    local line path seen=$'\n'
    [ -f "$1" ] || return 0
    [ -r "$1" ] || return 1
    while IFS= read -r line || [ -n "$line" ]; do
        line="${line%$'\r'}"
        path="${line#"${line%%[![:space:]]*}"}"
        path="${path%"${path##*[![:space:]]}"}"
        [ -n "$path" ] && [ "${path:0:1}" != "#" ] || continue
        path="$(realpath -m -- "$path")"
        [[ "$seen" == *$'\n'"$path"$'\n'* ]] && continue
        seen+="$path"$'\n'
        printf '%s\n' "$path"
    done <"$1"
}

# jq reads the file as text and parses it itself: a file that is not exactly one JSON value is a problem of the config,
# while an unreadable file or a failing jq fails the call.
aq_config_check() {
    local problems branch nul
    problems="$(jq -Rrs "$AQ_CONFIG_JQ"'
        (try {value: fromjson} catch null) as $doc
        | if $doc == null then "not valid JSON (exactly one JSON value expected)" else $doc.value | problems end' "$1")" || return 1
    if [ -z "$problems" ]; then
        # The parsed value hides a NUL in a key and in a member that a later one of the same name replaced: the stream of
        # the file shows every key and value as written.
        nul="$(jq -n --stream '[inputs | select(length == 2) | (.[0][] | strings), (.[1] | strings) | select(explode | any(. == 0))] | length' "$1")" \
            || return 1
        [ "$nul" = 0 ] || problems="a NUL character is not allowed (in a key or a repeated member)"
    fi
    if [ -z "$problems" ]; then
        branch="$(jq -r '.base_branch // empty' "$1")" || return 1
        if [ -n "$branch" ] && ! git check-ref-format --branch "$branch" >/dev/null 2>&1; then
            problems="base_branch: a branch name expected (git check-ref-format rejects «$branch»)"
        fi
    fi
    [ -z "$problems" ] || printf '%s\n' "$problems"
}

aq_config_warnings() {
    jq -Rrs "$AQ_CONFIG_JQ"'(try fromjson catch null) | unknown' "$1"
}

# $1 quoted for a POSIX shell, in single quotes.
aq_shell_quote() {
    local s="${1//\'/\'\\\'\'}"
    printf "'%s'" "$s"
}

aq_config_resolve() {
    local main="$1" file problems warning warnings resolved cache real_cache real_main cache_env="${AGENT_QUEUE_CACHE_DIR:-}"
    file="$main/$AQ_CONFIG_RELATIVE"
    if [[ "$cache_env" == *[[:cntrl:]]* ]]; then
        printf '[agent-queue] ERROR: AGENT_QUEUE_CACHE_DIR has a line break or control character.\n' >&2
        return 1
    fi
    # A literal ~ from the environment, expanded here like the config's.
    # shellcheck disable=SC2088
    case "$cache_env" in
        '' | /*) ;;
        '~') cache_env="$HOME" ;;
        '~/'*) cache_env="$HOME/${cache_env#\~/}" ;;
        *)
            printf '[agent-queue] ERROR: AGENT_QUEUE_CACHE_DIR must be an absolute path or ~/…, got «%s».\n' "$cache_env" >&2
            return 1
            ;;
    esac
    if [ ! -f "$file" ]; then
        printf '[agent-queue] ERROR: %s not found: this is not a project of the agent queue (agent-queue init sets one up).\n' "$file" >&2
        return 1
    fi
    problems="$(aq_config_check "$file")" || {
        printf '[agent-queue] ERROR: could not read %s.\n' "$file" >&2
        return 1
    }
    if [ -n "$problems" ]; then
        printf '[agent-queue] ERROR: %s is invalid:\n' "$file" >&2
        printf '%s\n' "$problems" | sed 's/^/[agent-queue]   /' >&2
        return 1
    fi
    warnings="$(aq_config_warnings "$file")" || {
        printf '[agent-queue] ERROR: could not read %s.\n' "$file" >&2
        return 1
    }
    while IFS= read -r warning; do
        [ -z "$warning" ] || printf '[agent-queue] warning: %s: unknown key %s (ignored)\n' "$file" "$warning" >&2
    done <<<"$warnings"
    resolved="$(jq -c --arg main "$main" --arg qmain "$(aq_shell_quote "$main")" --arg home "$HOME" --arg file "$file" \
        --arg cache_env "$cache_env" --argjson boost "$([ -f "$main/boost.json" ] && echo true || echo false)" '
        def home: if . == "~" then $home elif startswith("~/") then $home + .[1:] else . end;
        def cmd: gsub("<main>"; $qmain);
        {version, project, repo, main: $main, config: $file,
         base_branch: (.base_branch // "master"),
         cache_dir: (if $cache_env != "" then $cache_env else ((.cache_dir // "~/.cache/agent-queue-kit/\(.project)") | home) end),
         history_dirs: [(.history_dirs // [])[] | home],
         tests: {full: (.tests.full | cmd), filtered: (.tests.filtered | if . == null then null else cmd end),
            recorder: (.tests.recorder // "docker/test-result.sh")},
         data_rule}
        + (if has("worktree_setup") then {worktree_setup: (.worktree_setup | if . == null then null else {run: (.run | cmd)} end)} else {} end)
        + {worktree_cleanup: (.worktree_cleanup | if . == null then null
            else {run: (.run | cmd), report_if: (.report_if // null), hint: (.hint // null)} end),
         rebase_ignore: (.rebase_ignore // ["docs/changelog.md"]),
         automation: {name: .automation.name, trigger: .automation.trigger},
         after_merge: [(.after_merge // [])[]
            | (if has("run") then {run: (.run | map(cmd))} else {note} end)
              + (if has("if_changed") then {if_changed} else {} end) + (if has("if_running") then {if_running} else {} end)],
         entry_rule: (.entry_rule // (if $boost then "boost" else "files" end)),
         worktree_dependencies: (.worktree_dependencies // "shared"),
         autopilot: {app: (.autopilot.app | if . == null then null
            else {setup: (.setup | if . == null then null else cmd end), up: (.up | cmd), url, down: (.down | cmd)} end)}}
        | .test_results_dir = .cache_dir + "/test-results"' "$file")" || return 1
    # The queue's files inside the main checkout would make it dirty, and sync-main would never update it. Both paths are
    # compared canonical — symlinks of existing parts resolved, ./ and ../ gone — so that no alias slips through.
    cache="$(jq -r .cache_dir <<<"$resolved")" || return 1
    real_cache="$(realpath -m -- "$cache")" || return 1
    real_main="$(realpath -m -- "$main")" || return 1
    case "${real_cache%/}/" in
        "${real_main%/}/"*)
            printf '[agent-queue] ERROR: cache_dir %s is inside the main checkout %s: put it outside.\n' "$cache" "$main" >&2
            return 1
            ;;
    esac
    printf '%s\n' "$resolved"
}
