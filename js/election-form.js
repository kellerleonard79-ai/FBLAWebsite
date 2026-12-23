// The pop-up form that adds or edits an election.

const electionDialog = document.querySelector("#election-dialog");
const electionForm = document.querySelector("#election-form");
const electionFormMessage = document.querySelector("#election-form-message");
const electionFields = electionForm.elements;

// The election being edited. It is null while adding a new one.
let editedElection = null;

// The deadline field needs local time, written like 2026-01-31T15:00. Swedish dates
// are already written that way, except for the T.
function makeFieldTime(deadline) {
  return new Date(deadline).toLocaleString("sv-SE").slice(0, 16).replace(" ", "T");
}

function prepareElectionForm(election) {
  editedElection = election;
  resetForm(electionForm, electionFormMessage);
  document.querySelector("#election-dialog-title").textContent =
    election ? "Edit election" : "Add an election";

  if (election) {
    electionFields["election-name"].value = election.name;
    electionFields["election-deadline-field"].value = makeFieldTime(election.filing_deadline);
    electionFields["election-changes-field"].value = election.changes_allowed;
    electionFields["election-rules-field"].value = election.rules;
  }
}

function readElectionForm() {
  return {
    name: electionFields["election-name"].value.trim(),
    // toISOString adds the time zone, so the deadline is right everywhere.
    filing_deadline: new Date(electionFields["election-deadline-field"].value).toISOString(),
    changes_allowed: electionFields["election-changes-field"].value,
    rules: electionFields["election-rules-field"].value.trim(),
  };
}

async function saveElection() {
  const table = database.from("elections");
  const row = readElectionForm();
  const request = editedElection
    ? table.update(row).eq("id", editedElection.id)
    : table.insert(row);
  // "single" gives an error if no row was saved.
  const { data, error } = await request.select("id").single();

  // 23505 is the database's code for a value that must be unique but is not.
  if (error && error.code === "23505") {
    showMessage(electionFormMessage, "error",
      "Error: only one election can run at a time. Close the voting in the last one first.");
    return false;
  }
  if (error) {
    showMessage(electionFormMessage, "error", describeError(error));
    return false;
  }

  electionDialog.close();
  // A new election should show right away.
  shownElection = data;
  await showChanges("Success: the election was saved.", "details");
  return false;
}

setUpForm(electionForm, electionFormMessage, saveElection);
setUpClosing(electionDialog, document.querySelector("#election-cancel"));

// js/dialogs.js opens the pop-up for these buttons.
document.querySelector("#add-election-button")
  .addEventListener("click", () => prepareElectionForm(null));
document.querySelector("#edit-election-button")
  .addEventListener("click", () => prepareElectionForm(shownElection));
