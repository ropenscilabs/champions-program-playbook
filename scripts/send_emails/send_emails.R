# Send personalized emails in bulk ---------------------------------------------
#
# A thin wrapper around the mailmerge and gmailr packages: one email per row of
# a data frame, from a Markdown template. Used to invite people to apply, to
# confirm that applications arrived, and to send the results of the selection.
# See README.md and Appendix K of the playbook.
#
# The sender and the Google credentials are read from environment variables,
# so no email address or credential is stored in the code. Add them to your
# .Renviron (usethis::edit_r_environ()):
#
#   CHAMPIONS_SENDER_EMAIL=you@example.org
#   GMAILR_OAUTH_CLIENT=/path/to/your-google-oauth-client.json
#
# Packages: mailmerge, gmailr, cli, purrr, tibble, brio.
# Based on the carteropensci internal package developed by Maëlle Salmon

#' Send personalized emails from a Markdown template
#'
#' @param data Data frame with one row per person. It needs an `email` column
#'   (or the column named in `to_col`) and every column used in the template.
#' @param message_path Path to the Markdown template. It starts with a YAML
#'   header with the `subject`, and uses columns between curly braces, such as
#'   `{name}`, or R code, such as `{switch(from_where, ...)}`.
#' @param send `"preview"` (default) shows the emails without sending anything;
#'   `"draft"` creates them as drafts in Gmail; `"immediately"` sends them.
#'   mailmerge asks for confirmation before creating drafts or sending.
#' @param sender Gmail address that sends the emails.
#' @param oauth_client Path to the JSON file of your Google OAuth client.
#' @param to_col Name of the column with the email addresses.
#' @return When `send` is `"draft"` or `"immediately"`, a `data.frame` with one
#'   row per email, with `to` (recipient) and `success` (whether it worked).
#'   When `send` is `"preview"`, returns mailmerge's preview invisibly.
send_emails <- function(data, message_path,
                        send = c("preview", "draft", "immediately"),
                        sender = Sys.getenv("CHAMPIONS_SENDER_EMAIL"),
                        oauth_client = Sys.getenv("GMAILR_OAUTH_CLIENT"),
                        to_col = "email") {
  send <- match.arg(send)

  if (!file.exists(message_path)) {
    cli::cli_abort("Can't find the template: {message_path}.")
  }

  if (send != "preview") {
    if (!nzchar(sender)) {
      cli::cli_abort(
        "Set {.envvar CHAMPIONS_SENDER_EMAIL} in your .Renviron, or pass {.arg sender}."
      )
    }
    if (!nzchar(oauth_client) || !file.exists(oauth_client)) {
      cli::cli_abort(c(
        "Set {.envvar GMAILR_OAUTH_CLIENT} in your .Renviron to the path of your",
        "Google OAuth client JSON file, or pass {.arg oauth_client}."
      ))
    }
    gmailr::gm_auth_configure(path = oauth_client)
    gmailr::gm_auth(email = sender)
  }

  # mailmerge expects the template as a single string: a path or a vector of
  # lines would not separate the YAML header from the body correctly.
  message <- paste(brio::read_lines(message_path), collapse = "\n")

  result <- mailmerge::mail_merge(
    data    = data,
    message = message,
    to_col  = to_col,
    send    = send
  )

  if (send == "preview") {
    return(invisible(result))
  }

  purrr::map_df(result, parse_email_info)
}

# Turns one mailmerge result into a row with the recipient and whether the
# email was sent/drafted successfully.
parse_email_info <- function(email) {
  tibble::tibble(
    to = email$msg$header$To,
    success = email$success
  )
}
