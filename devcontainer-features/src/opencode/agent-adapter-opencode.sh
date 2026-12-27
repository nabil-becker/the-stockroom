#!/usr/bin/env bash
# agent-adapter-opencode: the OpenCode (https://opencode.ai) adapter of the participant component's
# contract (src/agents/NOTES.md "The adapter contract", ADR-0037). Installed on PATH by the opencode
# Feature; the participant component (the agents command) and dcf-registry handover call it.
#
#   agent-adapter-opencode <verb> <name> <folder> [-- opencode args...]
#     new        cd <folder> && opencode <args>
#     resume     cd <folder> && opencode --session <id> <args>, <id> the session of this folder
#                titled as the session name ($AGENT_SESSION_NAME, else the handle), else --continue
#                (the folder's last session, said): OpenCode's screen cannot name a session at start
#     hint       how to find and resume the participant by hand
#     run-once   one non-interactive turn: the prompt on stdin, the reply on stdout:
#                cd <folder> && opencode run <args>, the prompt passed on stdin (never an argument).
#                What the turn may do is OpenCode's own permission config; --auto only with
#                AGENT_ADAPTER_OPENCODE_AUTO=1
#     skills     (ADR-0064, ADR-0077) the component registry's skills in $COMPONENT_REGISTRY_SKILLS:
#                the ones every agent shares into <config>/skills, the agent's own into a folder
#                that new, resume and run-once add to the config's skills.paths; see "skills" below.
#                COMPONENT_REGISTRY_SKILLS_MODE split (default), shared or off;
#                COMPONENT_REGISTRY_FORGET=1 drops the agent's folder
#     skills-show  (read-only) the agent's own folder and skills, and the shared ones
#   agent-adapter-opencode supports   the verbs above that work, one per line
# Exit: 0 done, 1 failed, 2 bad use, 3 not supported.
# AGENT_MODEL (the component registry's agent definition, as provider/model) wins over --model in the
# args of new and resume; run-once is left as its caller sends it.
#
# Not supported (exit 3): start-bg, wake, attach, list, stop, logs, record, trust, the session-*
# verbs and mcp-attach. So an opencode participant is on-demand or ephemeral, never resident.
#
# OpenCode 1.x and 2.x both work, with two differences the adapter handles (seen on 1.19.6 and
# 2.6.7): 2.x runs a shared background server that never sees a client's environment, so a start
# that passes settings adds --standalone; and its screen takes no --model, so AGENT_MODEL travels in
# OPENCODE_CONFIG_CONTENT. OPENCODE_CONFIG_DIR is never used: on 1.19.6 it hides the global AGENTS.md.
set -u

die() { local rc="$1"; shift; printf 'agent-adapter-opencode: %s\n' "$*" >&2; exit "$rc"; }
note() { printf 'agent-adapter-opencode: %s\n' "$*" >&2; }

# skills: the shared hand-over below (dcf-skills.sh), in OpenCode's places under its global config
# folder, ${XDG_CONFIG_HOME:-~/.config}/opencode:
#   skills/, its personal skills folder: the skills every agent's view has alike;
#   registry-agents/<name>.<folder sum>/registry/skills, the agent's own folder, which no session
#     reads unless the adapter adds it to skills.paths (OPENCODE_CONFIG_CONTENT, this process only).
# A skills.paths entry beat a personal, project or .claude skill of the same name on both versions, so
# an agent's own skill is never shadowed. Each copy is marked owned (.component-registry); an
# unmarked folder is never touched. Owner-only (umask 077).
opencode_home() {
  case "${XDG_CONFIG_HOME:-}" in
    /*) printf '%s/opencode' "${XDG_CONFIG_HOME%/}" ;;
    *) printf '%s/.config/opencode' "$HOME" ;;
  esac
}
# The vendor's side of the shared hand-over below (dcf-skills.sh): OpenCode's places and words.
SK_CLI=opencode SK_OWN=skills
sk_home() { opencode_home; }
sk_reload_note() { echo "opencode: a session started from now on reads them; restart a running one (2.x: opencode service restart)."; }
sk_handover_clash() { :; }
sk_start_clash() { :; }
# >>> dcf-skills.sh: vendored verbatim from src/common/dcf-skills.sh by `task common:sync`; edit it there (task common:check) >>>
# shellcheck shell=bash
# dcf-skills.sh: the component registry's skills hand-over, shared by the CLI adapters that take
# resolved skills (agent-adapter-claude, agent-adapter-copilot; ADR-0064, ADR-0074, ADR-0077). It is
# not sourced at run time: each adapter carries it verbatim between a begin and an end marker
# line (the Taskfile's common:check names them), so an adapter stays one self-contained file; `task common:sync` writes the copies and `task
# common:check` (part of lint) fails on a stale one. Edit it here, never in an adapter.
#
# What it does, for one agent (<name> <folder>, the adapter's NAME and FOLDER), from the folder
# dcf-registry handover gives in COMPONENT_REGISTRY_SKILLS (one folder per skill, rendered from the
# CLI's templates):
#   <home>/skills, the CLI's personal skills folder: the skills every agent's view has alike, so a
#     session no agent started has them;
#   <home>/registry-agents/<name>.<folder sum>/registry/<own>, the agent's own folder: the rest of its
#     view, which the adapter passes with --add-dir <that>/registry to every session of the agent.
# Each agent's full view is kept in registry-agents/<key>/want and the split is recomputed from every
# agent's view at each hand-over (under registry-agents/.lock). COMPONENT_REGISTRY_SKILLS_MODE: split
# (default), shared (the whole view personal, no own folder), off (as forget);
# COMPONENT_REGISTRY_FORGET=1 drops the agent's folder; an agent whose folder is gone is dropped at
# any hand-over. Each copy is marked owned (.component-registry); a copy no longer wanted is removed;
# an unmarked skill folder is never touched. Idempotent; owner-only (umask 077).
#
# The adapter sets, before it uses these functions:
#   SK_CLI                      the word its lines start with (claude, copilot)
#   SK_OWN                      the skills folder under an added directory (.claude/skills, .github/skills)
#   sk_home                     prints the CLI's home (CLAUDE_CONFIG_DIR, COPILOT_HOME)
#   sk_reload_note <new> <personal folder>   what a running session must do to read the change (<new>: 1 when the
#                               personal folder was just created)
#   sk_handover_clash <skill> <personal folder>   a line when a personal or project skill of that
#                               name beats the agent's own copy in the CLI
#   sk_start_clash <skill>      the same at a start, as note lines
#   die <rc> <text>, note <text>, NAME, FOLDER
# Verbs: skills_handover (skills), skills_show (skills-show); at a start, sk_add_dir then
# sk_start_line.

SKILLS_MARK=.component-registry
REG_ADD=registry   # the added directory's folder name: a clashing skill runs as /registry:<name>
agents_skills_dir() { printf '%s/registry-agents' "$(sk_home)"; }
# agent_key <name> <folder>: the key is made from the folder's real path, so the hand-over and a start
# agree however it is written (the same as the path given when it is already real)
agent_key() { local f; f="$(cd "$2" 2>/dev/null && pwd -P)" || f="$2"; printf '%s.%s' "$1" "$(printf '%s' "$f" | cksum | cut -d' ' -f1)"; }
# agent_add_dir <name> <folder>: the folder passed with --add-dir for that agent
agent_add_dir() { printf '%s/%s/%s' "$(agents_skills_dir)" "$(agent_key "$1" "$2")" "$REG_ADD"; }
skill_name_ok() { [[ "$1" =~ ^[A-Za-z0-9_][A-Za-z0-9._-]*$ ]]; }

# put_skills <dest> <src root> <name>...: each named skill copied from <src root> into <dest>,
# marked owned; an unchanged one left; an unowned folder of that name never touched (PUT_MINE).
# Adds to PUT_COPIED, PUT_SAME, PUT_MINE; PUT_RC 1 when a copy failed.
put_skills() {
  local dest="$1" src="$2" nm tmp; shift 2
  for nm in "$@"; do
    if [ -e "$dest/$nm" ] && [ ! -f "$dest/$nm/$SKILLS_MARK" ]; then
      note "skills: $dest/$nm is not the registry's (no $SKILLS_MARK in it), so it is left as it is and the registry's $nm is not installed there."
      PUT_MINE=$((PUT_MINE + 1)); continue
    fi
    if [ -f "$dest/$nm/$SKILLS_MARK" ] && diff -rq -x "$SKILLS_MARK" "$src/$nm" "$dest/$nm" >/dev/null 2>&1; then PUT_SAME=$((PUT_SAME + 1)); continue; fi
    tmp="$dest/.$nm.new.$$"
    rm -rf "$tmp"
    if ! { mkdir -p "$tmp" && cp -R "$src/$nm/." "$tmp/"; } 2>/dev/null; then
      rm -rf "$tmp"; note "skills: copying $nm into $dest failed."; PUT_RC=1; continue
    fi
    printf '%s\n' "Owned by the component registry (dcf-registry): the next resolve replaces or removes this folder. Change the layer, not this copy." > "$tmp/$SKILLS_MARK"
    if ! { rm -rf "${dest:?}/$nm" && mv "$tmp" "$dest/$nm"; }; then
      rm -rf "$tmp"; note "skills: replacing $dest/$nm failed."; PUT_RC=1; continue
    fi
    PUT_COPIED=$((PUT_COPIED + 1))
  done
}
# prune_skills <dest> <name>...: owned copies in <dest> not named are removed; adds to PRUNED
prune_skills() {
  local dest="$1" d nm; shift
  local -A want=()
  for nm in "$@"; do want[$nm]=1; done
  for d in "$dest"/*/; do
    [ -f "$d$SKILLS_MARK" ] || continue
    nm="$(basename "$d")"
    [ -n "${want[$nm]:-}" ] && continue
    rm -rf "${dest:?}/$nm" && PRUNED=$((PRUNED + 1))
  done
  for d in "$dest"/.*.new.*; do [ -e "$d" ] && rm -rf "$d"; done
  return 0
}

# skills_show (ADR-0074; the optional verb skills-show <name> <folder>): what the CLI holds for the
# agent, read-only, one tab-separated line each:
#   own <its own folder, the one --add-dir passes, or ->    own-skills <names, or ->
#   shared <the personal folder>                            shared-skills <the registry's there, or ->
skills_show() {
  local pers rd nm d o='' sh=''
  pers="$(sk_home)/skills" rd="$(agent_add_dir "$NAME" "$FOLDER")"
  for d in "$pers"/*/; do [ -f "$d$SKILLS_MARK" ] && sh="$sh${sh:+ }$(basename "$d")"; done
  if [ -d "$rd/$SK_OWN" ]; then
    for d in "$rd/$SK_OWN"/*/; do [ -f "$d$SKILLS_MARK" ] && o="$o${o:+ }$(basename "$d")"; done
    printf 'own\t%s\nown-skills\t%s\n' "$rd" "${o:--}"
  else
    printf 'own\t-\nown-skills\t-\n'
  fi
  printf 'shared\t%s\nshared-skills\t%s\n' "$pers" "${sh:--}"
  return 0
}
# count_owned <folder>: how many skills in it the registry owns
count_owned() { local d n=0; for d in "$1"/*/; do [ -f "$d$SKILLS_MARK" ] && n=$((n + 1)); done; printf '%s' "$n"; }

skills_handover() {
  local src="${COMPONENT_REGISTRY_SKILLS:-}" forget='' pers base me a d nm fo new='' anew='' swept=0
  local pc ps pr pm oc os orr own='' ref ok smode="${COMPONENT_REGISTRY_SKILLS_MODE:-split}"
  [ "${COMPONENT_REGISTRY_FORGET:-}" = 1 ] && forget=1
  # (1.14.0, ADR-0074) the mode the agents list (registry-skills) or the container
  # (COMPONENT_REGISTRY_SKILLS_MODE) chose: split (the default), shared (the whole view personal, the
  # latest hand-over wins, no own folder), off (as forget)
  case "$smode" in
    split | shared) ;;
    off) forget=1 ;;
    *) die 2 "skills: COMPONENT_REGISTRY_SKILLS_MODE is '$smode', not split, shared or off." ;;
  esac
  if [ -z "$forget" ]; then
    [ -n "$src" ] || die 2 "skills needs COMPONENT_REGISTRY_SKILLS, the resolved skills folder (dcf-registry handover sets it)."
    [ -d "$src" ] || die 2 "skills: COMPONENT_REGISTRY_SKILLS is '$src', which is not a folder."
  fi
  pers="$(sk_home)/skills" base="$(agents_skills_dir)"
  [ -d "$pers" ] || new=1
  (umask 077 && mkdir -p "$pers" "$base") 2>/dev/null || die 1 "skills: cannot create $pers or $base."
  umask 077
  if command -v flock >/dev/null 2>&1; then
    exec 7>>"$base/.lock"
    flock -w "${AGENT_ADAPTER_SKILLS_WAIT:-60}" 7 || die 1 "skills: another hand-over has held $base/.lock for ${AGENT_ADAPTER_SKILLS_WAIT:-60}s; try again."
  fi
  me="$base/$(agent_key "$NAME" "$FOLDER")"
  if [ -z "$forget" ] && [ "$smode" = shared ]; then
    # shared: no own folder; the whole view into the personal folder, as before 1.14.0
    rm -rf "$me"
    local -a all=()
    for d in "$src"/*/; do nm="$(basename "$d")"; [ -d "$d" ] || continue; if skill_name_ok "$nm"; then all+=("$nm"); else note "skills: '$nm' is not a skill name; skipped."; fi; done
    PUT_RC=0 PUT_COPIED=0 PUT_SAME=0 PUT_MINE=0 PRUNED=0
    put_skills "$pers" "$src" "${all[@]+"${all[@]}"}"
    prune_skills "$pers" "${all[@]+"${all[@]}"}"
    [ "$PUT_MINE" -eq 0 ] || own=", $PUT_MINE left to their owner"
    echo "$SK_CLI: $((PUT_COPIED + PUT_SAME)) resolved skill(s) in $pers ($PUT_COPIED copied, $PUT_SAME unchanged, $PRUNED removed$own): $NAME's whole view (registry skills shared: the latest hand-over wins for every session)."
    sk_reload_note "$new" "$pers"
    return "$PUT_RC"
  fi
  if [ -n "$forget" ]; then
    if [ -d "$me" ]; then rm -rf "$me"; echo "$SK_CLI: $NAME's own registry skills ($me) removed."
    else echo "$SK_CLI: $NAME has no registry skills of its own here; nothing to remove."; fi
  else
    [ -d "$me/$REG_ADD/$SK_OWN" ] || anew=1
    mkdir -p "$me/$REG_ADD/$SK_OWN" || die 1 "skills: cannot create $me."
    rm -rf "$me/.want.new"
    { mkdir -p "$me/.want.new" && cp -R "$src/." "$me/.want.new/"; } 2>/dev/null || { rm -rf "$me/.want.new"; die 1 "skills: copying the view into $me failed."; }
    if ! { rm -rf "$me/want" && mv "$me/.want.new" "$me/want"; }; then die 1 "skills: replacing $me/want failed."; fi
    printf '%s\t%s\t%s\n' "$NAME" "$FOLDER" "${COMPONENT_REGISTRY_PATH:-}" > "$me/agent"
  fi
  # an agent whose folder is gone is dropped (its sessions cannot start there any more)
  for a in "$base"/*/; do
    a="${a%/}"
    [ "$a" = "$me" ] && continue
    fo="$(cut -f2 "$a/agent" 2>/dev/null)"
    if [ -z "$fo" ] || [ ! -d "$fo" ]; then rm -rf "$a"; swept=$((swept + 1)); fi
  done
  # the split: a skill every agent's view has alike is personal, every other one is the agent's own
  local -a mirrors=() shared=() union=()
  local -A sk_seen=() isshared=()
  for a in "$base"/*/want; do [ -d "$a" ] && mirrors+=("$a"); done
  for a in "${mirrors[@]+"${mirrors[@]}"}"; do
    for d in "$a"/*/; do
      [ -d "$d" ] || continue
      nm="$(basename "$d")"
      [ -n "${sk_seen[$nm]:-}" ] && continue
      sk_seen[$nm]=1
      if skill_name_ok "$nm"; then union+=("$nm"); else note "skills: '$nm' is not a skill name; skipped."; fi
    done
  done
  for nm in "${union[@]+"${union[@]}"}"; do
    ok=1 ref=''
    for a in "${mirrors[@]}"; do
      [ -d "$a/$nm" ] || { ok=0; break; }
      if [ -z "$ref" ]; then ref="$a/$nm"; elif ! diff -rq "$ref" "$a/$nm" >/dev/null 2>&1; then ok=0; break; fi
    done
    [ "$ok" -eq 1 ] && { shared+=("$nm"); isshared[$nm]=1; }
  done
  # 1. every agent's own folder gets what it newly needs, 2. the personal folder becomes the shared
  # set, 3. each own folder drops what it no longer needs: a running session never misses a skill
  local -a mine_names=()
  PUT_RC=0
  for a in "${mirrors[@]+"${mirrors[@]}"}"; do
    local -a own_names=()
    for d in "$a"/*/; do nm="$(basename "$d")"; [ -d "$d" ] && skill_name_ok "$nm" && [ -z "${isshared[$nm]:-}" ] && own_names+=("$nm"); done
    PUT_COPIED=0 PUT_SAME=0 PUT_MINE=0
    put_skills "${a%/want}/$REG_ADD/$SK_OWN" "$a" "${own_names[@]+"${own_names[@]}"}"
    if [ "${a%/want}" = "$me" ]; then oc="$PUT_COPIED" os="$PUT_SAME"; mine_names=("${own_names[@]+"${own_names[@]}"}"); fi
  done
  PUT_COPIED=0 PUT_SAME=0 PUT_MINE=0 PRUNED=0
  [ "${#mirrors[@]}" -gt 0 ] && put_skills "$pers" "${mirrors[0]}" "${shared[@]+"${shared[@]}"}"
  prune_skills "$pers" "${shared[@]+"${shared[@]}"}"
  pc="$PUT_COPIED" ps="$PUT_SAME" pm="$PUT_MINE" pr="$PRUNED"
  for a in "${mirrors[@]+"${mirrors[@]}"}"; do
    local -a keep=()
    for d in "$a"/*/; do nm="$(basename "$d")"; [ -d "$d" ] && [ -z "${isshared[$nm]:-}" ] && keep+=("$nm"); done
    PRUNED=0
    prune_skills "${a%/want}/$REG_ADD/$SK_OWN" "${keep[@]+"${keep[@]}"}"
    [ "${a%/want}" = "$me" ] && orr="$PRUNED"
  done
  [ "$pm" -eq 0 ] || own=", $pm left to their owner"
  echo "$SK_CLI: $((pc + ps)) resolved skill(s) in $pers ($pc copied, $ps unchanged, $pr removed$own): the ones every agent's view has alike."
  [ "$swept" -eq 0 ] || echo "$SK_CLI: $swept agent(s) whose folder is gone no longer have registry skills of their own."
  if [ -z "$forget" ]; then
    echo "$SK_CLI: $((${oc:-0} + ${os:-0})) of $NAME's own in $me/$REG_ADD/$SK_OWN (${oc:-0} copied, ${os:-0} unchanged, ${orr:-0} removed), read through --add-dir $me/$REG_ADD."
    for nm in "${mine_names[@]+"${mine_names[@]}"}"; do
      sk_handover_clash "$nm" "$pers"
    done
    if [ -n "$anew" ]; then
      echo "$SK_CLI: $NAME's own skills folder is new: its next start passes --add-dir; a session of it running now reads it after /add-dir $me/$REG_ADD."
    fi
  fi
  sk_reload_note "$new" "$pers"
  return "$PUT_RC"
}

# sk_add_dir <args>... (at a start): ADD_DIR, the agent's own folder for --add-dir ('' when it has no
# skills folder), SK_HAS (1 when the args name it already: --add-dir <it>, --add-dir=<it>, or among
# several folders after one --add-dir) and SK_ARGS, the args with --add-dir <it> added last when the
# folder is there and the args do not name it. The adapter then runs set -- "${SK_ARGS[@]}".
sk_add_dir() {
  local a inadd=''
  SK_HAS='' SK_ARGS=("$@")
  ADD_DIR="$(agent_add_dir "$NAME" "$FOLDER")"
  if [ ! -d "$ADD_DIR/$SK_OWN" ]; then ADD_DIR=''; return 0; fi
  for a in "$@"; do
    case "$a" in
      --add-dir) inadd=1 ;;
      --add-dir=*) inadd=''; [ "${a#--add-dir=}" = "$ADD_DIR" ] && SK_HAS=1 ;;
      -*) inadd='' ;;
      *) [ -n "$inadd" ] && [ "$a" = "$ADD_DIR" ] && SK_HAS=1 ;;
    esac
  done
  [ -n "$SK_HAS" ] || SK_ARGS+=(--add-dir "$ADD_DIR")
}
# sk_start_line (after sk_add_dir, when ADD_DIR is set): one line, what the start passes (ADR-0074: the
# Operator asked for it to be seen), then a clash line for each own skill a CLI-side skill beats
sk_start_line() {
  local d
  note "$NAME: registry skills: $(count_owned "$(sk_home)/skills") shared, $(count_owned "$ADD_DIR/$SK_OWN") own -> --add-dir $ADD_DIR${SK_HAS:+ (already in its args)}"
  for d in "$ADD_DIR/$SK_OWN"/*/; do
    [ -f "$d$SKILLS_MARK" ] || continue
    sk_start_clash "$(basename "$d")"
  done
}
# <<< dcf-skills.sh <<<

verb="${1:-}"
[ $# -gt 0 ] && shift
case "$verb" in
  supports) printf '%s\n' new resume hint run-once skills skills-show supports; exit 0 ;;
  '') die 2 "usage: agent-adapter-opencode <verb> <name> <folder> [-- opencode args]" ;;
  start-bg | wake | attach | list | stop | logs | record | trust | mcp-attach | session-busy | session-stop | session-remove)
    die 3 "'$verb' is not supported" ;;
  new | resume | hint | run-once | skills | skills-show) ;;
  *) die 3 "'$verb' is not supported" ;;
esac

[ $# -ge 2 ] || die 2 "$verb needs <name> <folder>"
NAME="$1" FOLDER="$2"; shift 2
# --extras (the contract's flag for stop) means nothing here; what follows the first -- is opencode's
while [ "${1:-}" = --extras ]; do shift; done
if [ "${1:-}" = -- ]; then shift; fi
SNAME="$NAME"
case "${AGENT_SESSION_NAME-}" in
  '') ;;
  *$'\n'* | *$'\r'* | *$'\t'*) note "$NAME: AGENT_SESSION_NAME has a line break or a tab; using the handle as the session name." ;;
  *) SNAME="$AGENT_SESSION_NAME" ;;
esac
[ -d "$FOLDER" ] || die 1 "$NAME: folder $FOLDER does not exist"
# the shared hand-over names --add-dir, which OpenCode does not have: its lines are put right here
# rather than changing the other adapters' copies of the helper
skills_say() {
  local out rc
  out="$(skills_handover)"; rc=$?
  [ -z "$out" ] || printf '%s\n' "$out" | sed -E \
    -e 's#, read through --add-dir .*/registry\.$#, added to skills.paths when the adapter starts it.#' \
    -e 's#its next start passes --add-dir; a session of it running now reads it after /add-dir .*$#its next start by the adapter reads it.#'
  return "$rc"
}
case "$verb" in
  skills) skills_say; exit $? ;;
  skills-show) skills_show; exit $? ;;
  hint)
    echo "$NAME: list its sessions with: cd '$FOLDER' && opencode session list; resume with: opencode --session <id> (or --continue for the last one). Title it '$SNAME' (/rename) for the adapter to find it."
    exit 0 ;;
esac

command -v opencode >/dev/null 2>&1 || die 1 "opencode is not on PATH"
cd "$FOLDER" || die 1 "$NAME: cannot enter $FOLDER"
# the major version ("1.19.6", "opencode v2.6.7")
MAJOR="$(opencode --version </dev/null 2>/dev/null | grep -oE '[0-9]+\.[0-9]+\.[0-9]+' | head -n 1)"
MAJOR="${MAJOR%%.*}"
[ -n "$MAJOR" ] || MAJOR=1

# The model: the registry's AGENT_MODEL replaces any --model in the args of new and resume.
CONFIG_MODEL=''
if [ -n "${AGENT_MODEL-}" ] && [ "$verb" != run-once ]; then
  model_re='^[A-Za-z0-9._-]+/[][A-Za-z0-9._:/@#-]+$'
  if [ "${#AGENT_MODEL}" -gt 100 ] || ! [[ "$AGENT_MODEL" =~ $model_re ]]; then
    note "$NAME: AGENT_MODEL is not one provider/model word, which OpenCode needs; starting without it (use model.opencode in the definition)."
  else
    model_args=() model_was='' skip=0
    for a in "$@"; do
      if [ "$skip" -eq 1 ]; then model_was="$a"; skip=0; continue; fi
      case "$a" in
        --model | -m) skip=1 ;;
        --model=*) model_was="${a#--model=}" ;;
        *) model_args+=("$a") ;;
      esac
    done
    [ -z "$model_was" ] || note "$NAME: the component registry's model $AGENT_MODEL replaces --model $model_was from the args."
    set -- ${model_args[@]+"${model_args[@]}"}
    if [ "$MAJOR" -ge 2 ]; then CONFIG_MODEL="$AGENT_MODEL"; else set -- --model "$AGENT_MODEL" "$@"; fi
  fi
fi

# The agent's own registry skills and, on 2.x, its model: added to OPENCODE_CONFIG_CONTENT, for this
# process only, over whatever the caller already put there. A value jq cannot read is left as it is.
ADD_DIR="$(agent_add_dir "$NAME" "$FOLDER")"
[ -d "$ADD_DIR/$SK_OWN" ] && [ "$(count_owned "$ADD_DIR/$SK_OWN")" -gt 0 ] || ADD_DIR=''
if [ -n "$ADD_DIR$CONFIG_MODEL" ]; then
  if ! command -v jq >/dev/null 2>&1; then
    note "$NAME: jq is not on PATH, so its own registry skills and model are not passed."
  else
    # 1.x replaces skills.paths across config sources instead of joining them: carry the ones the
    # config files already give (2.x joins them itself)
    have='[]'
    if [ -n "$ADD_DIR" ] && [ "$MAJOR" -lt 2 ]; then
      have="$(opencode debug config </dev/null 2>/dev/null | jq -c '.skills.paths // []' 2>/dev/null)" || have='[]'
      [ -n "$have" ] || have='[]'
    fi
    if content="$(printf '%s' "${OPENCODE_CONFIG_CONTENT:-{\}}" | jq -c --arg dir "${ADD_DIR:+$ADD_DIR/$SK_OWN}" --arg model "$CONFIG_MODEL" --argjson have "$have" '
        if $model != "" then .model = $model else . end
        | if $dir == "" then .
          elif (.skills | type) == "array" then .skills = (.skills + [$dir] | unique)
          else .skills.paths = (($have + (.skills.paths // [])) - [$dir] + [$dir]) end' 2>/dev/null)" && [ -n "$content" ]; then
      export OPENCODE_CONFIG_CONTENT="$content"
      [ "$MAJOR" -lt 2 ] || set -- --standalone "$@"
      if [ -n "$ADD_DIR" ] && [ "$verb" != run-once ]; then
        note "$NAME: registry skills: $(count_owned "$(sk_home)/skills") shared, $(count_owned "$ADD_DIR/$SK_OWN") own -> skills.paths $ADD_DIR/$SK_OWN"
      fi
    else
      note "$NAME: OPENCODE_CONFIG_CONTENT is not JSON that jq reads; left as it is, so its own registry skills and model are not passed."
    fi
  fi
fi

case "$verb" in
  new) exec opencode "$@" ;;
  resume)
    sid=''
    if command -v jq >/dev/null 2>&1; then
      sid="$(opencode session list --format json </dev/null 2>/dev/null | jq -r --arg t "$SNAME" --arg d "$(pwd -P)" 'map(select(.title == $t and .directory == $d)) | sort_by(.updated) | last | .id // empty' 2>/dev/null)" || sid=''
    fi
    if [ -n "$sid" ]; then exec opencode --session "$sid" "$@"; fi
    note "$NAME: no session of this folder is titled '$SNAME'; continuing the folder's last one."
    exec opencode --continue "$@" ;;
  run-once)
    prompt="$(cat)"
    case "$prompt" in *[![:space:]]*) ;; *) die 2 "run-once reads the prompt from stdin and got none" ;; esac
    case "${AGENT_ADAPTER_OPENCODE_AUTO:-}" in 1 | true | yes) set -- --auto "$@" ;; esac
    exec opencode run "$@" <<< "$prompt" ;;
esac
