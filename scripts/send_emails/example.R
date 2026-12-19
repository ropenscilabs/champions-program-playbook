# Example: invite people to apply, one batch per language

# Run it from the root of the repository. The contact list here is made up:
# keep real contact lists outside any repository.

library(dplyr)

source("scripts/send_emails/send_emails.R")

contacts <- readr::read_csv("scripts/send_emails/example-contacts.csv")

# 1. Remove the people who already applied to the current call.
# `applicants` is the list of applications, exported from the application form.
# contacts <- contacts |> filter(!email %in% applicants$email)

# 2. One batch per language, each with its own template.
contacts_en <- contacts |> filter(language == "English")

# 3. Preview first: nothing is sent.
send_emails(contacts_en, "scripts/send_emails/templates/personal-invitation.md")

# 4. Create drafts, check a few in Gmail, and send them from there.

send_emails(contacts_en, "scripts/send_emails/templates/personal-invitation.md", send = "draft")

# Confirm to all applicants that their application arrived.

# send_emails(applicants, "scripts/send_emails/templates/application-received.md", send = "draft")
