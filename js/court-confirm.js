// Asks before removing a candidate or clearing the votes, then does it.

const confirmDialog = document.querySelector("#confirm-dialog");
const confirmForm = document.querySelector("#confirm-form");
const confirmMessage = document.querySelector("#confirm-message");
const clearButton = document.querySelector("#clear-button");

// The function that runs if the admin says yes. It returns the database's answer.
let confirmedAction = null;
let successText = "";
let headingAfterward = "";

function openConfirmDialog(title, text, buttonText, button) {
  document.querySelector("#confirm-title").textContent = title;
  document.querySelector("#confirm-text").textContent = text;
  document.querySelector("#confirm-button").textContent = buttonText;
  clearMessage(confirmMessage);
  button.dataset.opens = "confirm-dialog";
  openDialog(button);
}

function askToRemoveCandidate(candidate, button) {
  // "single" gives an error if no row was removed.
  confirmedAction = () => database
    .from("court_candidates").delete().eq("id", candidate.id).select("id").single();
  successText = "Success: the candidate was removed.";
  headingAfterward = "candidates-title";
  openConfirmDialog("Remove this candidate?",
    `${candidate.name} will no longer be on the ${candidate.title} list. Votes already cast ` +
    "for them stay in the results.",
    "Remove candidate", button);
}

function askToClearVotes() {
  confirmedAction = () => database.rpc("clear_court_votes");
  successText = "Success: all votes were cleared.";
  headingAfterward = "results-title";
  openConfirmDialog("Clear all votes?",
    "This erases the votes from every grade, and every student number can vote again. Only do " +
    "this after a test. You cannot undo it.",
    "Clear all votes", clearButton);
}

async function doConfirmedAction() {
  const { error } = await confirmedAction();
  if (error) {
    showMessage(confirmMessage, "error", describeError(error));
    return false;
  }

  confirmDialog.close();
  await showChanges(successText, headingAfterward);
  return false;
}

setUpForm(confirmForm, confirmMessage, doConfirmedAction);
setUpClosing(confirmDialog, document.querySelector("#confirm-cancel"));
clearButton.addEventListener("click", askToClearVotes);
