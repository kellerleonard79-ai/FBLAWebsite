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
  nameField.value = committee ? committee.name : "";
  descriptionField.value = committee ? committee.description : "";
  document.querySelector("#committee-dialog-title").textContent =
    committee ? "Edit committee" : "Add a committee";

  // Clear anything left from the last time the form was open.
  clearMessage(committeeMessage);
  nameField.removeAttribute("aria-invalid");
  document.querySelector("#committee-name-error").textContent = "";
}

function openEditForm(committee, button) {
  prepareForm(committee);
  button.dataset.opens = "committee-dialog";
  openDialog(button);
}

// ---------- Saving ----------

// "single" gives an error if no row was saved. Without it, a blocked update would
// look like it worked.
function saveRow(row) {
  const table = database.from("committees");
  const request = editedCommittee
    ? table.update(row).eq("id", editedCommittee.id)
    : table.insert(row);
  return request.select("id").single();
}

async function saveCommittee() {
  const { error } = await saveRow({
    name: nameField.value.trim(),
    description: descriptionField.value.trim(),
  });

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

// Closing in the middle of a save could mix up two committees, so wait until it ends.
function isSaving() {
  return document.querySelector("#committee-save").disabled;
}

setUpForm(committeeForm, committeeMessage, saveCommittee);

// js/dialogs.js opens the pop-up for this button.
document.querySelector("#add-button").addEventListener("click", () => prepareForm(null));

document.querySelector("#committee-cancel").addEventListener("click", function () {
  if (!isSaving()) {
    committeeDialog.close();
  }
});

// The browser sends "cancel" when someone presses Escape.
committeeDialog.addEventListener("cancel", function (event) {
  if (isSaving()) {
    event.preventDefault();
  }
});
