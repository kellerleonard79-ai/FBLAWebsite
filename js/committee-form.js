// The pop-up form that adds a committee or edits its name and description.

const committeeDialog = document.querySelector("#committee-dialog");
const committeeForm = document.querySelector("#committee-form");
const committeeMessage = document.querySelector("#committee-message");
const nameField = document.querySelector("#committee-name");
const descriptionField = document.querySelector("#committee-description");

// The committee being edited. It is null while adding a new one.
let editedCommittee = null;

// ---------- Opening the form ----------

function prepareForm(committee) {
  editedCommittee = committee;
  resetForm(committeeForm, committeeMessage);
  document.querySelector("#committee-dialog-title").textContent =
    committee ? "Edit committee" : "Add a committee";

  if (committee) {
    nameField.value = committee.name;
    descriptionField.value = committee.description;
  }
}

function openEditForm(committee, button) {
  prepareForm(committee);
  button.dataset.opens = "committee-dialog";
  openDialog(button);
}

// ---------- Saving ----------

async function saveCommittee() {
  const row = {
    name: nameField.value.trim(),
    description: descriptionField.value.trim(),
  };
  const { error } = await saveRow("committees", row, editedCommittee);

  // 23505 is the database's code for a value that must be unique but is not.
  if (error && error.code === "23505") {
    showMessage(committeeMessage, "error",
      "Error: another committee already has this name. Choose a different one.");
    return false;
  }
  if (error) {
    showMessage(committeeMessage, "error",
      "Error: this committee was not saved. Check your internet and try again. If it still " +
      "does not work, reload the page.");
    return false;
  }

  committeeDialog.close();
  await showChanges("Success: the committee was saved.");
  return false;
}

// ---------- Setup ----------

setUpForm(committeeForm, committeeMessage, saveCommittee);
setUpClosing(committeeDialog, document.querySelector("#committee-cancel"));

// js/dialogs.js opens the pop-up for this button.
document.querySelector("#add-button").addEventListener("click", () => prepareForm(null));
