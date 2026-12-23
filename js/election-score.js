// The pop-up form where an admin saves a candidate's interview score and notes.
// Scores are only for admins to look at. They never change who wins.

const scoreDialog = document.querySelector("#score-dialog");
const scoreForm = document.querySelector("#score-form");
const scoreMessage = document.querySelector("#score-message");
const scoreField = document.querySelector("#score-number");
const notesField = document.querySelector("#score-notes");

let scoredCandidate = null;

function openScoreForm(candidate, button) {
  scoredCandidate = candidate;
  resetForm(scoreForm, scoreMessage);
  document.querySelector("#score-title").textContent =
    `Interview score for ${candidate.members.full_name}`;

  if (candidate.interview_scores) {
    scoreField.value = candidate.interview_scores.score ?? "";
    notesField.value = candidate.interview_scores.notes;
  }
  button.dataset.opens = "score-dialog";
  openDialog(button);
}

async function saveScore() {
  const { error } = await database.rpc("save_interview_score", {
    which_candidate: scoredCandidate.id,
    // Without this, an empty score would not be saved as empty.
    new_score: scoreField.value === "" ? null : scoreField.value,
    new_notes: notesField.value.trim(),
  });
  if (error) {
    showMessage(scoreMessage, "error", describeError(error));
    return false;
  }

  scoreDialog.close();
  await showChanges("Success: the interview score was saved.", "races");
  return false;
}

setUpForm(scoreForm, scoreMessage, saveScore);
setUpClosing(scoreDialog, document.querySelector("#score-cancel"));
