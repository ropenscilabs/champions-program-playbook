# Scripts for running the Champions Program

These scripts automate repetitive parts of running a cohort. They are
described in **Appendix K. Scripts and automation** of the playbook.

| Folder | Script | What it does | Playbook chapter |
|---|---|---|---|
| `github_projects/` | `gh_project_manager.R` | Creates a GitHub Project v2 for a cohort, with every program task as an issue (labels and milestones included). Downloads a cohort's issues to reuse them in the next one. | Planning a cohort; Infrastructure and tools |
| `github_projects/` | `issues-cp.csv` | The task list for a cohort: 124 issues in 10 milestones, based on the 2026-2027 cohort. Base for the next cohort. | All chapters in Part II |
| `github_projects/` | `issues_template.csv` | A short example of the CSV format. | Appendix K |
| `assign_reviewers/` | `assign_reviewers.R` | Randomly assigns two independent reviewers to each application, with balanced workload, conflicts of interest and a connected reviewer network. | Selection and matching |

> TODO: turn these scripts into an R package.

**Never commit data about participants.** Use application IDs instead of names, 
keep links to internal forms as placeholders such as
`[Link to the Airtable form]`, 
and keep real reviewer lists and assignments in the private cohort folder.

## Cohort task list with GitHub Projects

### Yearly workflow

1. Download the issues of the previous cohort's project to a CSV, with
   `reset_assignees = TRUE`.
2. Edit the CSV: replace `YYYY-YYYY` in the label with the new cohort
   (for example `champions-program-2027-2028`), fill in assignees, and add,
   remove or update tasks.
3. Create the new cohort's project and issues from the edited CSV.
4. At the end of the cohort, download the issues again: that CSV is the base
   for the next cohort.

The validation step stops if any title, label or milestone still contains
`YYYY`.

### Requirements

```r
install.packages(c("gh", "readr", "purrr", "cli", "glue"))  # purrr >= 1.0.0
```

A GitHub Personal Access Token (PAT) with the `repo` scope (issues, labels,
milestones) and the `project` scope (Projects v2). `repo` and `admin:org` do
not give access to Projects: without `project`, downloading or creating a
project fails. Check the scopes of your token with `gh::gh_whoami()`. If the
organization uses SSO, authorize the token for it ("Configure SSO" in the
token settings). Set the token with:

```r
gitcreds::gitcreds_set()
```

Assignees should have access to the repository. If GitHub refuses an issue,
the script reports the error and goes on with the next one; the returned
table shows which issues failed.

### CSV format

| Column | Required | Description | Example |
|---|:---:|---|---|
| `title` | Yes | Issue title | `"Organize Champions Kick off meeting"` |
| `description` | Yes (may be empty) | Issue body. Use `\n` for line breaks. | `"- [ ] Task 1\n- [ ] Task 2"` |
| `labels` | Yes | Comma-separated labels | `"champions-program-2027-2028"` |
| `assignees` | Yes (may be empty) | Comma-separated GitHub usernames | `"user1,user2"` |
| `milestone` | No | Milestone name, created if it does not exist | `"Selection"` |

Current milestones in `issues-cp.csv`: Recruitment (47 issues), Selection (12),
Onboarding (8), Training (11), Community Building (6), Communication (19),
Infrastructure (3), Administrative (8), Offboarding (6), Evaluation (4).

Downloaded files contain internal data (assignees, Zoom links, internal forms,
contract amounts). Clean them before committing, as described in the
workflow above.

### Main functions

| Function | Description |
|---|---|
| `create_project_with_issues(csv_path, owner, repo, project_title, is_org)` | Creates a Project v2 and all the issues in the CSV, and adds them to the project |
| `create_issues_only(csv_path, owner, repo)` | Creates the issues without a project |
| `download_issues(owner, repo, output_path, state, labels_filter, reset_assignees)` | Downloads a repository's issues (pull requests excluded) to a CSV |
| `download_project_issues(owner, project_number, output_path, is_org, reset_assignees)` | Downloads a Project v2's issues to a CSV |

Helper functions: `validate_issues_csv()`, `parse_comma_separated()`,
`process_description()`, `get_existing_labels()`, `ensure_labels_exist()`,
`create_single_issue()`, `create_issues_from_df()`,
`get_or_create_milestones()`, `create_user_project()`, `create_org_project()`,
`create_project_by_id()`, `add_issue_to_project()`.

### Examples

```r
source("github_projects/gh_project_manager.R")

# 1. Download the previous cohort's project, without assignees
download_project_issues(
  owner           = "[organization]",
  project_number  = 3,
  output_path     = "issues-cp.csv",
  is_org          = TRUE,
  reset_assignees = TRUE
)

# 2. Edit issues-cp.csv

# 3. Create the new cohort's project
create_project_with_issues(
  csv_path      = "issues-cp.csv",
  owner         = "[owner]",
  repo          = "[repository]",
  project_title = "Champions Program 2027-2028",
  is_org        = FALSE
)
```

Use `is_org = TRUE` when `owner` is an organization.
`create_issues_only()` and `download_issues()` take the same `owner` and
`repo` arguments; `download_issues()` also filters by `state` (`"open"`,
`"closed"`, `"all"`) and `labels_filter`.

## Assigning reviewers to applications

```r
source("assign_reviewers/assign_reviewers.R")

applications <- read.csv("applications.csv")$id  # IDs, never names
reviewers    <- c("Reviewer A", "Reviewer B", "Reviewer C")  # from the private folder
conflicts    <- data.frame(application = "APP-012", reviewer = "Reviewer B")

res <- assign_reviewers(applications, reviewers, k = 2,
                        conflicts = conflicts, seed = 2027)

res$assignments  # one row per application, reviewer_1 and reviewer_2
res$load         # applications per reviewer
res$shared       # applications each pair of reviewers shares
res$connected    # TRUE if all reviewers are linked through shared applications

write.csv(res$assignments, "reviewer_assignments.csv", row.names = FALSE)
```

What it guarantees:

- Every application gets `k` different reviewers.
- Reviewers differ by at most one application in workload, unless conflicts of interest make that impossible.
- Declared conflicts of interest are respected.
- The reviewer network is connected: it redraws, up to `max_tries` times, until every reviewer is linked to every other one through shared applications.
  The agreement analysis and the model that adjusts for reviewer severity need this.

Record the `seed` you used, so the draw can be reproduced.

Run `Rscript assign_reviewers/assign_reviewers.R` to see an example with 79 applications and 12 reviewers.
