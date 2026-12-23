// The pop-up form that adds a candidate or edits one.

const candidateDialog = document.querySelector("#candidate-dialog");
const candidateForm = document.querySelector("#candidate-form");
const candidateMessage = document.querySelector("#candidate-message");
const nameField = document.querySelector("#candidate-name");
const titleField = document.querySelector("#candidate-title");
const orderField = document.querySelector("#candidate-order");

// The candidate being edited. It is null while adding a new one.
let editedCandidate = null;

// ---------- Opening and closing the form ----------

function showTitleChoices() {
  // Removes every choice except the first one, which is "Choose one".
  titleField.length = 1;
  titles.forEach((one) => titleField.add(new Option(`Grade ${one.grade}: ${one.title}`, one.title)));
}

function prepareForm(candidate) {
  editedCandidate = candidate;
  candidateForm.reset();
  clearMessage(candidateMessage);
  candidateForm.querySelectorAll(".field-error").forEach((error) => error.textContent = "");
  candidateForm.querySelectorAll("[aria-invalid]")
    .forEach((field) => field.removeAttribute("aria-invalid"));

  showTitleChoices();
  nameField.value = candidate ? candidate.name : "";
  titleField.value = candidate ? candidate.title : "";
  orderField.value = candidate ? candidate.sort_order : 1;
  document.querySelector("#candidate-dialog-title").textContent =
    candidate ? "Edit candidate" : "Add a candidate";
  document.querySelector("#candidate-votes-note").hidden = candidate === null;
}

function openEditForm(candidate, button) {
  prepareForm(candidate);
  button.dataset.opens = "candidate-dialog";
  openDialog(button);
}

// Closing in the middle of a save could mix up two candidates, so wait until it
// ends. js/forms.js turns the save button off during a save.
function setUpClosing(dialog, cancelButton) {
  const isSaving = () => dialog.querySelector("button[type='submit']").disabled;

  cancelButton.addEventListener("click", function () {
    if (!isSaving()) {
      dialog.close();
    }
  });
  // The browser sends "cancel" when someone presses Escape.
  dialog.addEventListener("cancel", function (event) {
    if (isSaving()) {
      event.preventDefault();
    }
  });
}

// ---------- Saving ----------

// "single" gives an error if no row was saved. Without it, a blocked update would
// look like it worked.
function saveRow(row) {
  const table = database.from("court_candidates");
  const request = editedCandidate
    ? table.update(row).eq("id", editedCandidate.id)
    : table.insert(row);
  return request.select("id").single();
}

async function saveCandidate() {
  const { error } = await saveRow({
    name: nameField.value.trim(),
    title: titleField.value,
    sort_order: orderField.value,
  });

  // 23505 is the database's code for a value that must be unique but is not.
  if (error && error.code === "23505") {
    showMessage(candidateMessage, "error",
      "Error: this name is already on that list. If two people have the same name, add a " +
      "middle initial.");
    return false;
  }
  if (error) {
    showMessage(candidateMessage, "error",
      "Error: this candidate was not saved. Check your internet and try again. If it still " +
      "does not work, reload the page.");
    return false;
  }

  candidateDialog.close();
  await showChanges("Success: the candidate was saved.", "candidates-title");
  return false;
}

setUpForm(candidateForm, candidateMessage, saveCandidate);
setUpClosing(candidateDialog, document.querySelector("#candidate-cancel"));

// js/dialogs.js opens the pop-up for this button.
document.querySelector("#add-button").addEventListener("click", () => prepareForm(null));
