# Onboarding issues for Champions, mentors, instructors and reviewers ----------
#
# Creates one onboarding issue per person, from the issue templates in
# ISSUE_TEMPLATE/, in a private repository used only for onboarding. Use a
# different repository from the one with the cohort tasks: everyone invited to
# this repository can see all its issues. See README.md and the onboarding
# templates appendix of the playbook.
#
# Workflow:
#   1. invite_participants(): invites each person to the repository.
#   2. Wait until they accept the invitation. GitHub does not let you assign an
#      issue to someone without access, and does not notify them of mentions.
#   3. create_onboarding_issues(): creates one issue per person and assigns it.
#   4. At the end of the cohort, remove_participants() removes their access.
#
# Packages: gh, cli, purrr, tibble, yaml. Needs a GitHub token with the `repo`
# scope (gitcreds::gitcreds_set()). Run every function with `dry_run = TRUE`
# (the default) first.

library(gh)
library(cli)
library(purrr)
library(tibble)

#' Read an issue template: YAML header and body
#'
#' @param path Path to a Markdown issue template.
#' @return A list with `title`, `labels` and `body`.
read_issue_template <- function(path) {
  lines <- readLines(path, encoding = "UTF-8", warn = FALSE)
  limits <- which(lines == "---")
  if (length(limits) < 2 || limits[1] != 1) {
    cli_abort("{.file {path}} does not start with a YAML header between `---` lines.")
  }
  header <- yaml::yaml.load(paste(lines[2:(limits[2] - 1)], collapse = "\n"))
  body <- paste(lines[-seq_len(limits[2])], collapse = "\n")
  list(title = header$title, labels = unlist(header$labels), body = trimws(body))
}

#' Replace `{column}` placeholders with the values of one person
#'
#' @param text Text with placeholders such as `{name}`.
#' @param values Named list of values.
#' @return The text with the placeholders replaced. Stops if a placeholder has
#'   no value, so no issue is created with `{...}` left in it.
fill_placeholders <- function(text, values) {
  for (key in names(values)) {
    value <- values[[key]]
    if (length(value) == 1 && !is.na(value) && value != "") {
      text <- gsub(paste0("{", key, "}"), value, text, fixed = TRUE)
    }
  }
  left <- unique(regmatches(text, gregexpr("\\{[a-z_]+\\}", text))[[1]])
  if (length(left) > 0) {
    cli_abort("Missing values for {.val {left}}. Add those columns to `people`.")
  }
  text
}

#' Is the person a collaborator of the repository?
is_collaborator <- function(owner, repo, username) {
  tryCatch({
    gh("GET /repos/{owner}/{repo}/collaborators/{username}",
       owner = owner, repo = repo, username = username)
    TRUE
  }, error = \(e) FALSE)
}

#' Invite participants to the onboarding repository
#'
#' @param people Data frame with a `gh_user` column.
#' @param owner,repo Owner and name of the private onboarding repository.
#' @param permission Access level. `"push"` (write) lets people tick the boxes
#'   of their own issue; with `"pull"` (read) they can only comment.
#' @param dry_run If `TRUE`, only shows who would be invited.
#' @return A tibble with `gh_user` and `status`, invisibly.
invite_participants <- function(people, owner, repo, permission = c("push", "pull", "triage"),
                                dry_run = TRUE) {
  permission <- match.arg(permission)
  users <- unique(people$gh_user)
  status <- map_chr(users, \(user) {
    if (is_collaborator(owner, repo, user)) return("already a collaborator")
    if (dry_run) return("would be invited")
    tryCatch({
      gh("PUT /repos/{owner}/{repo}/collaborators/{username}",
         owner = owner, repo = repo, username = user, permission = permission)
      "invited"
    }, error = \(e) paste("error:", conditionMessage(e)))
  })
  result <- tibble(gh_user = users, status = status)
  cli_alert_info("{sum(status %in% c('invited', 'would be invited'))} invitation(s), {sum(status == 'already a collaborator')} already collaborator(s).")
  invisible(result)
}

#' Create one onboarding issue per person
#'
#' @param people Data frame with one row per person and the columns `role`
#'   (`champion`, `mentor`, `instructor` or `reviewer`, the name of the
#'   template), `name`, `gh_user`, and every other placeholder the template
#'   uses (for example `mentor_gh_user`, `kickoff_date`, `review_deadline`).
#'   See example-people.csv.
#' @param owner,repo Owner and name of the private onboarding repository.
#' @param cohort Cohort, as it appears in the titles, e.g. `"2027-2028"`. It is
#'   also added as a label.
#' @param year Year used in the Slack channel names, e.g. `"2028"`.
#' @param pm_gh_user GitHub username of the Program Manager.
#' @param templates_dir Folder with the issue templates.
#' @param dry_run If `TRUE` (default), shows the issues without creating them.
#' @return A tibble with one row per person: `role`, `gh_user`, `title`,
#'   `status` and `url`, invisibly.
create_onboarding_issues <- function(people, owner, repo, cohort, year, pm_gh_user,
                                     templates_dir = "ISSUE_TEMPLATE", dry_run = TRUE) {
  required <- c("role", "name", "gh_user")
  missing_cols <- setdiff(required, names(people))
  if (length(missing_cols) > 0) cli_abort("`people` needs the column(s) {.val {missing_cols}}.")

  results <- pmap(people, \(...) {
    person <- list(...)
    path <- file.path(templates_dir, paste0(person$role, ".md"))
    if (!file.exists(path)) cli_abort("There is no template {.file {path}} for role {.val {person$role}}.")
    template <- read_issue_template(path)
    values <- c(person, list(cohort = cohort, year = year, pm_gh_user = pm_gh_user))
    title <- fill_placeholders(template$title, values)
    body <- fill_placeholders(template$body, values)
    labels <- unique(c(template$labels, cohort))

    if (dry_run) {
      cli_h2(title)
      cli_text("Labels: {.val {labels}} | Assignee: {.val {person$gh_user}}")
      cat(body, "\n")
      return(tibble(role = person$role, gh_user = person$gh_user, title = title,
                    status = "preview", url = NA_character_))
    }

    if (!is_collaborator(owner, repo, person$gh_user)) {
      cli_alert_warning("Skipped {.val {person$gh_user}}: has not accepted the invitation yet.")
      return(tibble(role = person$role, gh_user = person$gh_user, title = title,
                    status = "not a collaborator yet", url = NA_character_))
    }
    tryCatch({
      issue <- gh("POST /repos/{owner}/{repo}/issues",
                  owner = owner, repo = repo, title = title, body = body,
                  labels = as.list(labels), assignees = list(person$gh_user))
      cli_alert_success("Created: {title}")
      tibble(role = person$role, gh_user = person$gh_user, title = title,
             status = "created", url = issue$html_url)
    }, error = \(e) {
      cli_alert_danger("Error with {title}: {conditionMessage(e)}")
      tibble(role = person$role, gh_user = person$gh_user, title = title,
             status = paste("error:", conditionMessage(e)), url = NA_character_)
    })
  })
  invisible(list_rbind(results))
}

#' Remove participants' access at the end of the cohort
#'
#' Also cancels invitations that were never accepted.
#'
#' @param people Data frame with a `gh_user` column.
#' @param owner,repo Owner and name of the onboarding repository.
#' @param dry_run If `TRUE`, only shows who would be removed.
#' @return A tibble with `gh_user` and `status`, invisibly.
remove_participants <- function(people, owner, repo, dry_run = TRUE) {
  users <- unique(people$gh_user)
  pending <- gh("GET /repos/{owner}/{repo}/invitations", owner = owner, repo = repo, .limit = Inf)
  pending <- set_names(map_int(pending, "id"), map_chr(pending, \(x) x$invitee$login))
  status <- map_chr(users, \(user) {
    if (dry_run) return("would be removed")
    tryCatch({
      if (user %in% names(pending)) {
        gh("DELETE /repos/{owner}/{repo}/invitations/{invitation_id}",
           owner = owner, repo = repo, invitation_id = pending[[user]])
        "invitation cancelled"
      } else {
        gh("DELETE /repos/{owner}/{repo}/collaborators/{username}",
           owner = owner, repo = repo, username = user)
        "removed"
      }
    }, error = \(e) paste("error:", conditionMessage(e)))
  })
  invisible(tibble(gh_user = users, status = status))
}

# Example ----------------------------------------------------------------------
#
# people <- readr::read_csv("example-people.csv", col_types = readr::cols(.default = "c"))
# invite_participants(people, "<OWNER>", "champions-onboarding-2027-2028")
# invite_participants(people, "<OWNER>", "champions-onboarding-2027-2028", dry_run = FALSE)
# # ...when they have accepted:
# create_onboarding_issues(people, "<OWNER>", "champions-onboarding-2027-2028",
#                          cohort = "2027-2028", year = "2028", pm_gh_user = "<PM_GH_USER>")
# create_onboarding_issues(people, "<OWNER>", "champions-onboarding-2027-2028",
#                          cohort = "2027-2028", year = "2028", pm_gh_user = "<PM_GH_USER>",
#                          dry_run = FALSE)
