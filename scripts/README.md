# Scripts for running the Champions Program

These scripts automate repetitive parts of running a cohort. They are
described in **Appendix K. Scripts and automation** of the playbook.

| Folder | Script | What it does | Playbook chapter |
|---|---|---|---|
| [`github_projects/`](#cohort-task-list-with-github-projects) | `gh_project_manager.R` | Creates a GitHub Project v2 for a cohort, with every program task as an issue (labels and milestones included). Downloads a cohort's issues to reuse them in the next one. | Planning a cohort; Infrastructure and tools |
| [`github_projects/`](#cohort-task-list-with-github-projects) | `issues-cp.csv` | The task list for a cohort: 124 issues in 10 milestones, based on the 2026-2027 cohort. Base for the next cohort. | All chapters in Part II |
| [`github_projects/`](#cohort-task-list-with-github-projects) | `issues_template.csv` | A short example of the CSV format. | Appendix K |
| [`assign_reviewers/`](#assigning-reviewers-to-applications) | `assign_reviewers.R` | Randomly assigns two independent reviewers to each application, with balanced workload, conflicts of interest and a connected reviewer network. | Selection and matching |
| [`onboarding_issues/`](#onboarding-issues) | `onboarding_issues.R`, `ISSUE_TEMPLATE/` | Creates one onboarding issue per Champion, mentor, instructor or reviewer in a private onboarding repository, from GitHub issue templates. | Onboarding |
| [`send_emails/`](#sending-personalized-emails) | `send_emails.R` | Sends personalized emails in bulk from Markdown templates, through Gmail. | Recruitment; Selection and matching; Communications |

> TODO: turn these scripts into an R package.

**Never commit data about participants.** Use application IDs instead of names, 
keep links to internal forms as placeholders such as
`[Link to the Airtable form]`, 
and keep real reviewer lists and assignments in the private cohort folder.

## Contents

- [Cohort task list with GitHub Projects](#cohort-task-list-with-github-projects): create a GitHub project for each cohort with all the program tasks.
  - [Yearly workflow](#yearly-workflow)
  - [Requirements](#requirements)
  - [CSV format](#csv-format)
  - [Main functions](#main-functions)
  - [Examples](#examples)
- [Assigning reviewers to applications](#assigning-reviewers-to-applications): assign two independent reviewers to each application.
- [Sending personalized emails](#sending-personalized-emails): send emails in bulk to applicants and contacts.
  - [Requirements](#requirements-1)
  - [Templates](#templates)
  - [Workflow](#workflow)
- [Onboarding issues](#onboarding-issues): one onboarding issue per person, in a private repository.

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

[Back to contents](#contents)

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

[Back to contents](#contents)

## Sending personalized emails

`send_emails/send_emails.R` sends one email per row of a data frame, from a
Markdown template. It is a thin wrapper around the
[mailmerge](https://github.com/andrie/mailmerge) and
[gmailr](https://gmailr.r-lib.org/) packages. We use it to invite people to
apply, to confirm that applications arrived, to update applicants on the
selection, and to send the results. The emails for each stage are listed in
the Communications chapter of the playbook.

| File | What it is |
|---|---|
| `send_emails/send_emails.R` | The `send_emails()` function |
| `send_emails/example.R` | An example: filter the contacts, preview, create drafts |
| `send_emails/example-contacts.csv` | A made-up contact list with the columns the templates use |
| `send_emails/templates/personal-invitation.md` | Invitation to apply, personalized by how you know each person |
| `send_emails/templates/application-received.md` | Confirmation that the application arrived |

More templates are in Appendices B, C and D of the playbook.

### Requirements

```r
install.packages(c("gmailr", "pak"))
pak::pak("andrie/mailmerge")
```

1. **Google credentials.** Create an OAuth client of type "Desktop app" in a
   Google Cloud project of your organization, with the Gmail API enabled, and
   download its JSON file. Keep it outside any repository. The
   [gmailr documentation](https://gmailr.r-lib.org/) explains the steps.
2. **Environment variables.** Add the sender and the path to the JSON file to
   your `.Renviron` (`usethis::edit_r_environ()`), and restart R:

   ```
   CHAMPIONS_SENDER_EMAIL=you@example.org
   GMAILR_OAUTH_CLIENT=/path/to/your-google-oauth-client.json
   ```

   The code never stores an email address or a credential.

### Templates

A template is a Markdown file with a YAML header for the subject. Use the
columns of the data frame between curly braces, or R code that uses them:

```markdown
---
subject: 'Your application to the rOpenSci Champions Program'
---

Hi {name},

I have your contact because {switch(from_where,
  previous_applicant = 'you applied to a previous cohort of the program',
  info_event = 'you took part in one of the information events of the program',
  'you are part of the R community')}.
```

Always give `switch()` a last value without a name. If a row has a value of
`from_where` that is not in the list and there is no default, glue returns an
empty text and the whole email is empty.

### Workflow

```r
source("scripts/send_emails/send_emails.R")

contacts <- read.csv("contacts.csv", fileEncoding = "UTF-8")  # outside the repository

# One batch per language, each with its own template
contacts_en <- contacts[contacts$language == "English", ]

send_emails(contacts_en, "scripts/send_emails/templates/personal-invitation.md")  # preview
send_emails(contacts_en, "scripts/send_emails/templates/personal-invitation.md",
            send = "draft")                                                       # drafts
```

1. Update the contact list and remove the people who already applied.
2. Split the list by language, and by region when the cohort focuses on one.
3. Preview the emails, then create them as drafts. mailmerge asks for
   confirmation before creating drafts or sending.
4. Check a few drafts in Gmail, and send them from there, or run again with
   `send = "immediately"`.

Keep contact lists and applicant data out of any repository: they contain
personal data. Include in every invitation a way to ask not to receive more
emails.

[Back to contents](#contents)

## Onboarding issues

`onboarding_issues/` has GitHub issue templates to onboard each Champion,
mentor, instructor and application reviewer, and functions to create one
issue per person from a table. The templates are also in the onboarding
templates appendix of the playbook.

Use a **private repository only for onboarding**, one per cohort, separate
from the repository with the cohort tasks: everyone invited to a repository
can see all its issues. Never ask for personal information in the issues.

### Requirements

```r
install.packages(c("gh", "cli", "purrr", "tibble", "yaml", "readr"))
```

A GitHub token with the `repo` scope (`gitcreds::gitcreds_set()`), from an
account with admin access to the onboarding repository (needed to invite
people).

### Templates

| File | For |
|---|---|
| `ISSUE_TEMPLATE/champion.md` | Champions |
| `ISSUE_TEMPLATE/mentor.md` | Mentors |
| `ISSUE_TEMPLATE/instructor.md` | Instructors of a workshop |
| `ISSUE_TEMPLATE/reviewer.md` | Application reviewers |
| `ISSUE_TEMPLATE/config.yml` | Turns off blank issues in the repository |

Copy the folder to `.github/ISSUE_TEMPLATE/` in the onboarding repository
to use them from the "New issue" menu. The words between curly braces, such
as `{name}` or `{kickoff_date}`, are replaced by `create_onboarding_issues()`,
or by hand when you create an issue from the menu. `{cohort}`, `{year}` and
`{pm_gh_user}` are arguments of the function; the rest are columns of the
table of people.

### Functions

| Function | What it does |
|---|---|
| `invite_participants()` | Invites each person to the repository. With `permission = "push"` (default) they can tick the boxes in their issue; with `"pull"` they can only comment. |
| `create_onboarding_issues()` | Creates one issue per person from the template of their `role`, fills in the placeholders and assigns it to the person. Skips people who have not accepted the invitation yet. Stops if a placeholder has no value. |
| `remove_participants()` | Removes access at the end of the cohort, and cancels invitations never accepted. |

All of them have `dry_run = TRUE` by default: they show what they would do
without changing anything.

### Workflow

```r
source("onboarding_issues/onboarding_issues.R")

# A table with one row per person, kept outside the repository.
# example-people.csv shows the columns with made-up people.
people <- readr::read_csv("people.csv", col_types = readr::cols(.default = "c"))

# 1. Invite people, and wait until they accept
invite_participants(people, "<OWNER>", "champions-onboarding-2027-2028", dry_run = FALSE)

# 2. Preview and then create the issues
create_onboarding_issues(people, "<OWNER>", "champions-onboarding-2027-2028",
                         cohort = "2027-2028", year = "2028",
                         pm_gh_user = "<PM_GH_USER>")
create_onboarding_issues(people, "<OWNER>", "champions-onboarding-2027-2028",
                         cohort = "2027-2028", year = "2028",
                         pm_gh_user = "<PM_GH_USER>", dry_run = FALSE)

# 3. At the end of the cohort
remove_participants(people, "<OWNER>", "champions-onboarding-2027-2028", dry_run = FALSE)
```
