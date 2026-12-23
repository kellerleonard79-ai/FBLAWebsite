// Asks before deleting a meeting or an agenda item, then deletes it.

const deleteDialog = document.querySelector("#delete-dialog");
const deleteForm = document.querySelector("#delete-form");
const deleteMessage = document.querySelector("#delete-message");

// What the question is about: the table, the row's id, and what to do afterward.
let rowToDelete = null;

function openDeleteQuestion(title, name, warning, button) {
  document.querySelector("#delete-title").textContent = title;
  document.querySelector("#delete-name").textContent = name;
  document.querySelector("#delete-warning").textContent = warning;
  clearMessage(deleteMessage);
  button.dataset.opens = "delete-dialog";
  openDialog(button);
}

function askToDeleteMeeting(meeting, button) {
  rowToDelete = {
    table: "meetings",
    id: meeting.id,
    showChanges: () => showMeetingChanges("Success: the meeting was deleted."),
  };
  openDeleteQuestion("Delete this meeting?", describeMeeting(meeting),
    "This also deletes its agenda and everyone's attendance. You cannot undo this.", button);
}

function askToDeleteAgendaItem(item, button) {
  rowToDelete = {
    table: "agenda_items",
    id: item.id,
    showChanges: () => showAgendaChanges("Success: the agenda item was deleted."),
  };
  openDeleteQuestion("Delete this agenda item?", item.content,
    "This also deletes its notes. You cannot undo this.", button);
}

async function deleteRow() {
  // "single" gives an error if no row was deleted.
  const { error } = await database
    .from(rowToDelete.table)
    .delete()
    .eq("id", rowToDelete.id)
    .select("id")
    .single();
  if (error) {
    showMessage(deleteMessage, "error",
      "Error: this was not deleted. Check your internet and try again. If it still does " +
      "not work, reload the page.");
    return false;
  }

  deleteDialog.close();
  await rowToDelete.showChanges();
  return false;
}

setUpForm(deleteForm, deleteMessage, deleteRow);
setUpClosing(deleteDialog, document.querySelector("#delete-cancel"));
