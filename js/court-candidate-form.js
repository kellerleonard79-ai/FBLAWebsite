// The pop-up form that adds a candidate or edits one.

const candidateDialog = document.querySelector("#candidate-dialog");
const candidateForm = document.querySelector("#candidate-form");
const candidateMessage = document.querySelector("#candidate-message");
const nameField = document.querySelector("#candidate-name");
const titleField = document.querySelector("#candidate-title");
const orderField = document.querySelector("#candidate-order");

// The candidate being edited. It is null while adding a new one.
let editedCandidate = null;

// ---------- Opening the form ----------

function showTitleChoices() {
  // Removes every choice except the first one, which is "Choose one".
  titleField.length = 1;
  titles.forEach((courtTitle) => titleField.add(
    new Option(`Grade ${courtTitle.grade}: ${courtTitle.title}`, courtTitle.title)));
}

function prepareForm(candidate) {
  editedCandidate = candidate;
  resetForm(candidateForm, candidateMessage);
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

// ---------- Saving ----------

async function saveCandidate() {
  const row = {
    name: nameField.value.trim(),
    title: titleField.value,
    sort_order: orderField.value,
  };
  const { error } = await saveRow("court_candidates", row, editedCandidate);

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
