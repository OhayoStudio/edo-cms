# Run using bin/ci
#
# The checks of .github/workflows/ci.yml on this machine, in under a minute, plus the
# workflow linters when they are installed. GitHub still runs CI on every pull request here;
# a site built on this template can rely on this run alone to save Actions minutes. A green
# run on a clean, pushed commit sets the `ci/local` commit status, which shows as a check on
# the pull request: commit, push, then run this.

require "open3"

def on_path?(command) = system("command -v #{command} > /dev/null 2>&1")

# The output of a git command, or nil when git fails: a failure must never read as "clean".
def git_output(*args)
  out, status = Open3.capture2("git", *args, err: File::NULL)
  out.strip if status.success?
end

# Sets `ci/local` on the commit the run started on. Returns [ set?, message ]. It sets nothing
# when the status would not describe what was tested, or when GitHub refuses it.
def signoff(start_sha, clean_at_start)
  return [ false, "gh is not installed. Install it (brew install gh), sign in and run bin/ci again." ] unless on_path?("gh")
  return [ false, "HEAD could not be read." ] unless start_sha
  return [ false, "the run started with uncommitted changes. Commit, push and run bin/ci again." ] unless clean_at_start
  return [ false, "files changed during the run. Commit or discard them, push, then run bin/ci again." ] unless git_output("status", "--porcelain") == ""
  return [ false, "HEAD moved during the run. Push the new commit, then run bin/ci again." ] unless git_output("rev-parse", "HEAD") == start_sha

  _out, err, status = Open3.capture3(
    "gh", "api", "repos/{owner}/{repo}/statuses/#{start_sha}",
    "-f", "state=success", "-f", "context=ci/local", "-f", "description=bin/ci passed locally"
  )
  return [ true, "ci/local set to success on #{start_sha[0, 8]}." ] if status.success?

  detail = err.lines.map(&:strip).find { |line| !line.empty? }
  [ false, "GitHub refused it#{" (#{detail})" if detail}. Is the commit pushed and gh signed in?" ]
end

# What the run tests, noted before the first check.
start_sha = git_output("rev-parse", "HEAD")
clean_at_start = git_output("status", "--porcelain") == ""

# True too when origin/main can't be read, so a doubt never skips the linters.
workflows_changed = !system("git diff --quiet origin/main...HEAD -- .github/workflows 2> /dev/null") ||
  git_output("status", "--porcelain", ".github/workflows") != ""

CI.run do
  # The workflow linters are optional (`brew install actionlint zizmor`), except on a branch
  # that changes a workflow.
  # A site with no workflow left has nothing to lint.
  linters = Dir.glob(".github/workflows/*.{yml,yaml}").any? ? { "actionlint" => "actionlint", "zizmor" => "zizmor --quiet .github/workflows" } : {}
  linters.each do |tool, command|
    if on_path?(tool)
      step "Workflows: #{tool}", command
    elsif workflows_changed
      step "Workflows: #{tool} is not installed and this branch changes .github/workflows (brew install #{tool})", "false"
    else
      echo "Skipping #{tool}: not installed, and no workflow changed.", type: :subtitle
    end
  end

  step "Style: Ruby", "bin/rubocop"
  step "Security: Importmap vulnerability audit", "bin/importmap audit"
  step "Security: Brakeman code analysis", "bin/brakeman --no-pager"
  step "Tests: Rails", "bin/rails db:test:prepare test"

  # The signoff never fails the run.
  if success?
    set, message = signoff(start_sha, clean_at_start)
    if set
      echo message, type: :success
    else
      echo "No commit status set: #{message}", type: :error
    end
  else
    failure "CI failed. Do not merge or deploy.", "Fix the issues and run bin/ci again."
  end
end
