// Asks before deleting something, then deletes it. A page that uses this needs the same
// "delete-dialog" that pages/meetings.html has.

const deleteDialog = document.querySelector("#delete-dialog");
const deleteForm = document.querySelector("#delete-form");
const deleteMessage = document.querySelector("#delete-message");

const deleteErrorText = "Error: this was not deleted. Check your internet and try again. " +
  "If it still does not work, reload the page.";

// What the pop-up is asking about: its title, name, and warning, and two functions.
// "action" deletes it, and returns an error message, or an empty string if it worked.
// "showChanges" then shows the change on the page.
let deleteQuestion = null;

function openDeleteQuestion(newQuestion, button) {
  deleteQuestion = newQuestion;
  document.querySelector("#delete-title").textContent = deleteQuestion.title;
  document.querySelector("#delete-name").textContent = deleteQuestion.name;
  document.querySelector("#delete-warning").textContent = deleteQuestion.warning;
  clearMessage(deleteMessage);
  button.dataset.opens = "delete-dialog";
  openDialog(button);
}

// The "action" for anything that is only one row in the database.
async function deleteOneRow(tableName, id) {
  const { error } = await deleteRow(tableName, id);
  return error ? deleteErrorText : "";
}

async function deleteConfirmed() {
  const errorText = await deleteQuestion.action();
  if (errorText) {
    showMessage(deleteMessage, "error", errorText);
    return false;
  }

  deleteDialog.close();
  await deleteQuestion.showChanges();
  return false;
}

setUpForm(deleteForm, deleteMessage, deleteConfirmed);
setUpClosing(deleteDialog, document.querySelector("#delete-cancel"));
