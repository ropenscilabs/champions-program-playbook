# Assign reviewers to applications ---------------------------------------------
#
# Randomly assigns `k` independent reviewers to each application so that:
#   * every application gets exactly `k` different reviewers,
#   * workload is balanced (reviewers differ by at most one assignment,
#     unless conflicts of interest make that impossible),
#   * declared conflicts of interest are respected,
#   * the reviewer network stays connected, which the agreement analysis and
#     the reviewer-severity model need (all reviewers must be linked through
#     shared applications).
#
# Base R only: no packages needed.
#
# Used in: Selection and matching, steps 2 and 6 (mentor and Champion
# applications). See Appendix K in the playbook.

#' Assign reviewers to applications
#'
#' @param applications Character vector of application IDs. Use IDs, not
#'   applicant names.
#' @param reviewers Character vector of reviewer IDs or names.
#' @param k Number of reviews per application (default 2).
#' @param conflicts Optional data.frame with columns `application` and
#'   `reviewer`: pairs that must not be assigned.
#' @param seed Optional integer for a reproducible draw. Record it if you use it.
#' @param max_tries Number of draws to attempt until the reviewer network is
#'   connected.
#' @return A list with:
#'   * `assignments`: data.frame, one row per application, columns
#'     `application`, `reviewer_1` ... `reviewer_k`.
#'   * `load`: number of applications per reviewer.
#'   * `shared`: reviewer x reviewer matrix with the number of applications
#'     each pair reviewed together (diagonal = load).
#'   * `connected`: TRUE if every reviewer is linked to every other one
#'     through shared applications.
assign_reviewers <- function(applications, reviewers, k = 2,
                             conflicts = NULL, seed = NULL, max_tries = 100) {
  applications <- unique(as.character(applications))
  reviewers    <- unique(as.character(reviewers))

  if (length(reviewers) < k) {
    stop("You need at least ", k, " reviewers to give ", k,
         " reviews per application.")
  }
  if (!is.null(conflicts)) {
    if (!all(c("application", "reviewer") %in% names(conflicts))) {
      stop("`conflicts` needs the columns `application` and `reviewer`.")
    }
    unknown <- setdiff(conflicts$reviewer, reviewers)
    if (length(unknown) > 0) {
      warning("Conflicts name reviewers not in the list: ",
              paste(unknown, collapse = ", "))
    }
  }
  if (!is.null(seed)) set.seed(seed)

  for (try in seq_len(max_tries)) {
    result <- draw_once(applications, reviewers, k, conflicts)
    if (result$connected) {
      if (try > 1) message("Connected reviewer network found on draw ", try, ".")
      return(result)
    }
  }
  warning("After ", max_tries, " draws the reviewer network is still not ",
          "connected. Check the conflicts of interest or add reviewers.")
  result
}

# One random, balanced draw (internal) ---------------------------------------
draw_once <- function(applications, reviewers, k, conflicts) {
  load <- setNames(integer(length(reviewers)), reviewers)
  out  <- matrix(NA_character_, nrow = length(applications), ncol = k)

  # Visit applications in random order so no application is always first.
  order_visit <- sample(seq_along(applications))

  for (i in order_visit) {
    app <- applications[i]
    blocked <- if (is.null(conflicts)) character(0) else
      conflicts$reviewer[conflicts$application == app]
    eligible <- setdiff(reviewers, blocked)

    if (length(eligible) < k) {
      stop("Application ", app, " has only ", length(eligible),
           " eligible reviewers after conflicts of interest.")
    }

    chosen <- character(0)
    for (slot in seq_len(k)) {
      candidates <- setdiff(eligible, chosen)
      lowest     <- candidates[load[candidates] == min(load[candidates])]
      pick       <- if (length(lowest) == 1) lowest else sample(lowest, 1)
      chosen     <- c(chosen, pick)
      load[pick] <- load[pick] + 1L
    }
    out[i, ] <- chosen
  }

  assignments <- data.frame(application = applications, out,
                            stringsAsFactors = FALSE)
  names(assignments) <- c("application", paste0("reviewer_", seq_len(k)))

  shared <- shared_matrix(assignments, reviewers)
  list(
    assignments = assignments,
    load        = load,
    shared      = shared,
    connected   = is_connected(shared)
  )
}

# Reviewer x reviewer matrix of shared applications (internal) ---------------
shared_matrix <- function(assignments, reviewers) {
  m <- matrix(0L, length(reviewers), length(reviewers),
              dimnames = list(reviewers, reviewers))
  cols <- grep("^reviewer_", names(assignments))
  for (r in seq_len(nrow(assignments))) {
    who <- unlist(assignments[r, cols])
    m[who, who] <- m[who, who] + 1L
  }
  m
}

# Is every reviewer reachable from every other one? (internal) ----------------
is_connected <- function(shared) {
  adj  <- shared > 0
  seen <- rownames(adj)[1]
  repeat {
    nxt <- union(seen, colnames(adj)[colSums(adj[seen, , drop = FALSE]) > 0])
    if (length(nxt) == length(seen)) break
    seen <- nxt
  }
  length(seen) == nrow(adj)
}

# Example ----------------------------------------------------------------------
# Runs only when the file is executed directly (Rscript assign_reviewers.R),
# not when it is sourced.
if (sys.nframe() == 0) {
  applications <- sprintf("APP-%03d", 1:79)        # IDs, never names
  reviewers    <- sprintf("Reviewer %s", LETTERS[1:12])
  conflicts    <- data.frame(application = "APP-001", reviewer = "Reviewer A")

  res <- assign_reviewers(applications, reviewers, k = 2,
                          conflicts = conflicts, seed = 2026)

  print(head(res$assignments))
  print(res$load)                        # 13 or 14 applications each
  cat("Pairs of reviewers who share at least one application:",
      sum(res$shared[upper.tri(res$shared)] > 0), "of",
      choose(length(reviewers), 2), "\n")
  cat("Reviewer network connected:", res$connected, "\n")

  # write.csv(res$assignments, "reviewer_assignments.csv", row.names = FALSE)
}
