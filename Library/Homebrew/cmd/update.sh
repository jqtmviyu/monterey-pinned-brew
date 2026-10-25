# Documentation defined in Library/Homebrew/cmd/update.rb

# HOMEBREW_LIBRARY 由 bin/brew 设置，ShellCheck 无法追踪其来源。
# shellcheck disable=SC2154
source "${HOMEBREW_LIBRARY}/Homebrew/utils/lock.sh"

# Git 路径由 Homebrew shim 解析，相关变量由 bin/brew 提供。
# shellcheck disable=SC2154
git() {
  if [[ -z "${GIT_EXECUTABLE}" ]]
  then
    GIT_EXECUTABLE="$("${HOMEBREW_LIBRARY}/Homebrew/shims/shared/git" --homebrew=print-path)"
    [[ -n "${GIT_EXECUTABLE}" ]] || odie "Can't find a working Git!"
  fi
  "${GIT_EXECUTABLE}" "$@"
}

# 选项需与 cmd/update.rb 中的 Homebrew::Cmd::Update 同步。
# 相关环境变量由 bin/brew 提供，ShellCheck 无法追踪其来源。
# shellcheck disable=SC2154
homebrew-update() {
  local option
  local cask_repository="${HOMEBREW_CASK_REPOSITORY}"
  local upstream_branch
  local current_revision
  local target_revision

  for option in "$@"
  do
    case "${option}" in
      -\? | -h | --help | --usage)
        brew help update
        exit $?
        ;;
      --verbose) HOMEBREW_VERBOSE=1 ;;
      --debug) HOMEBREW_DEBUG=1 ;;
      --quiet) HOMEBREW_QUIET=1 ;;
      --force) ;;
      --*) odie "Unsupported option: ${option}" ;;
      -*)
        [[ "${option}" =~ ^-[fvqd]+$ ]] || odie "Unsupported option: ${option}"
        [[ "${option}" == *v* ]] && HOMEBREW_VERBOSE=1
        [[ "${option}" == *q* ]] && HOMEBREW_QUIET=1
        [[ "${option}" == *d* ]] && HOMEBREW_DEBUG=1
        ;;
      *) odie "brew update only refreshes the homebrew/cask tap; it accepts no package names." ;;
    esac
  done

  if [[ -n "${HOMEBREW_DEBUG}" ]]
  then
    set -x
  fi

  if ! git --version &>/dev/null
  then
    odie "Git is required to update homebrew/cask."
  fi

  lock update
  export GIT_TERMINAL_PROMPT="0"
  export GIT_SSH_COMMAND="${GIT_SSH_COMMAND:-ssh} -oBatchMode=yes"

  if [[ ! -d "${cask_repository}" ]]
  then
    brew tap --force homebrew/cask
  fi

  if [[ "$(git -C "${cask_repository}" rev-parse --is-inside-work-tree 2>/dev/null)" != "true" ]]
  then
    odie "${cask_repository} is not a homebrew/cask Git repository."
  fi
  if [[ -n "$(git -C "${cask_repository}" status --porcelain)" ]]
  then
    odie "${cask_repository} has local changes. Commit or stash them before updating."
  fi
  if ! git -C "${cask_repository}" config --local --get remote.origin.url &>/dev/null
  then
    odie "${cask_repository} has no Git origin to update from."
  fi

  upstream_branch="$(git -C "${cask_repository}" symbolic-ref refs/remotes/origin/HEAD 2>/dev/null)"
  if [[ -z "${upstream_branch}" ]]
  then
    git -C "${cask_repository}" remote set-head origin --auto >/dev/null 2>&1
    upstream_branch="$(git -C "${cask_repository}" symbolic-ref refs/remotes/origin/HEAD 2>/dev/null)"
  fi
  upstream_branch="${upstream_branch#refs/remotes/origin/}"
  [[ -n "${upstream_branch}" ]] || odie "Unable to determine homebrew/cask's upstream branch."

  if [[ -n "${HOMEBREW_VERBOSE}" ]]
  then
    echo "Checking if we need to fetch ${cask_repository}..."
  fi
  current_revision="$(git -C "${cask_repository}" rev-parse HEAD)"
  if [[ -z "${HOMEBREW_QUIET}" ]]
  then
    ohai "Updating homebrew/cask..." >&2
  fi
  if [[ -n "${HOMEBREW_VERBOSE}" ]]
  then
    echo "Fetching ${cask_repository}..."
  fi
  git -C "${cask_repository}" fetch -q origin \
    "refs/heads/${upstream_branch}:refs/remotes/origin/${upstream_branch}" ||
    odie "Failed to fetch homebrew/cask from origin."
  target_revision="$(git -C "${cask_repository}" rev-parse -q --verify "refs/remotes/origin/${upstream_branch}")"

  if ! git -C "${cask_repository}" merge-base --is-ancestor "${current_revision}" "${target_revision}"
  then
    odie "homebrew/cask cannot be updated with a fast-forward; local history was preserved."
  fi

  if [[ "${current_revision}" == "${target_revision}" ]]
  then
    [[ -n "${HOMEBREW_QUIET}" ]] || echo "homebrew/cask is already up-to-date."
    return
  fi

  if [[ -n "${HOMEBREW_VERBOSE}" ]]
  then
    echo "Updating ${cask_repository}..."
  fi
  git -C "${cask_repository}" merge --ff-only "${target_revision}" ||
    odie "Failed to fast-forward homebrew/cask."
  [[ -n "${HOMEBREW_QUIET}" ]] || echo "Updated homebrew/cask to ${target_revision}."
}
