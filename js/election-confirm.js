// Asks "are you sure?" before a big change, then does it.

const confirmDialog = document.querySelector("#confirm-dialog");
const confirmForm = document.querySelector("#confirm-form");
const confirmMessage = document.querySelector("#confirm-message");

// What the pop-up is asking about. "action" is the function that runs if the admin
// says yes, and it returns the database's answer.
let question = null;

function askFirst(newQuestion, button) {
  question = newQuestion;
  document.querySelector("#confirm-title").textContent = question.title;
  document.querySelector("#confirm-text").textContent = question.text;
  document.querySelector("#confirm-button").textContent = question.buttonText;
  clearMessage(confirmMessage);
  button.dataset.opens = "confirm-dialog";
  openDialog(button);
}

// "single" gives an error if no row was deleted. Without it, a blocked delete would
// look like it worked.
function deleteRow(tableName, id) {
  return database.from(tableName).delete().eq("id", id).select("id").single();
}

async function doAction() {
  const { error } = await question.action();
  // 23503 is the database's code for a row that other rows still need.
  if (error && error.code === "23503") {
    showMessage(confirmMessage, "error",
      "Error: people have already applied, so this cannot be deleted.");
    return false;
  }
  if (error) {
    showMessage(confirmMessage, "error", describeError(error));
    return false;
  }

  confirmDialog.close();
  await showChanges(question.successText, question.part);
  return false;
}

setUpForm(confirmForm, confirmMessage, doAction);
setUpClosing(confirmDialog, document.querySelector("#confirm-cancel"));
