// Asks before deleting an announcement or a newsletter email, then deletes it.

const deleteDialog = document.querySelector("#delete-dialog");
const deleteForm = document.querySelector("#delete-form");
const deleteMessage = document.querySelector("#delete-message");

// What the question is about: the table, how to find the row, and what to do after.
let rowToDelete = null;

function openDeleteQuestion(title, name, button) {
  document.querySelector("#delete-title").textContent = title;
  document.querySelector("#delete-name").textContent = name;
  clearMessage(deleteMessage);
  button.dataset.opens = "delete-dialog";
  openDialog(button);
}

function askToDeleteAnnouncement(announcement, button) {
  rowToDelete = {
    table: "announcements",
    column: "id",
    value: announcement.id,
    showChanges: () => showAnnouncementChanges("Success: the announcement was deleted."),
  };
  openDeleteQuestion("Delete this announcement?", announcement.title, button);
}

function askToDeleteEmail(row, button) {
  rowToDelete = {
    table: "newsletter_emails",
    column: "email",
    value: row.email,
    showChanges: () => showNewsletterChanges("Success: the email was deleted."),
  };
  openDeleteQuestion("Delete this email?", row.email, button);
}

async function deleteRow() {
  // Remember the row, in case another one is chosen before this finishes.
  const { table, column, value, showChanges } = rowToDelete;
  const { error } = await database
    .from(table)
    .delete()
    .eq(column, value)
    .select(column)
    .single();
  if (error) {
    showMessage(deleteMessage, "error",
      "Error: this was not deleted. Check your internet and try again. If it still does " +
      "not work, reload the page.");
    return false;
  }

  deleteDialog.close();
  await showChanges();
  return false;
}

setUpForm(deleteForm, deleteMessage, deleteRow);
document.querySelector("#delete-cancel").addEventListener("click", () => deleteDialog.close());
