// Asks before deleting an announcement or a newsletter email. js/delete-dialog.js has the
// pop-up.

function askToDeleteAnnouncement(announcement, button) {
  openDeleteQuestion({
    title: "Delete this announcement?",
    name: announcement.title,
    warning: "You cannot undo this.",
    action: () => deleteOneRow("announcements", announcement.id),
    showChanges: () => showAnnouncementChanges("Success: the announcement was deleted."),
  }, button);
}

function askToDeleteEmail(email, button) {
  openDeleteQuestion({
    title: "Delete this email?",
    name: email,
    warning: "You cannot undo this.",
    action: () => deleteEmail(email),
    showChanges: () => showNewsletterChanges("Success: the email was deleted."),
  }, button);
}

// This table has no ids, so deleteOneRow cannot find the row.
async function deleteEmail(email) {
  const { error } = await database
    .from("newsletter_emails").delete().eq("email", email).select("email").single();
  return error ? deleteErrorText : "";
}
