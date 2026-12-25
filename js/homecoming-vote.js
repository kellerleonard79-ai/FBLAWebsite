// Runs the homecoming voting page: the voting code, the steps, and saving a vote.
// js/court-ballot.js fills in the names.

const voteMessage = document.querySelector("#vote-message");
const codeForm = document.querySelector("#code-form");
const numberForm = document.querySelector("#number-form");
const choiceForm = document.querySelector("#choice-form");
const reviewForm = document.querySelector("#review-form");
const startOverButton = document.querySelector("#start-over");
const goBackButton = document.querySelector("#go-back");

// Kept until the tab closes, so the code is typed only once even if the page is
// loaded again.
let votingCode = sessionStorage.getItem("courtVotingCode") || "";

// ---------- Moving between steps ----------

function showStep(stepId) {
  document.querySelectorAll("main .section").forEach(function (step) {
    step.hidden = step.id !== stepId;
  });
  // Tells screen reader users that the step changed.
  document.querySelector(`#${stepId} h2`).focus();
}

// Erases everything the last student typed.
function clearAnswers() {
  numberForm.reset();
  choiceForm.reset();
  clearBallot();
  document.querySelectorAll(".field-error").forEach((error) => error.textContent = "");
  document.querySelectorAll("[aria-invalid]")
    .forEach((field) => field.removeAttribute("aria-invalid"));
}

// P0001 is the database's code for an error message that we wrote ourselves in
// 006_homecoming_court.sql. Any other error means something went wrong.
function describeError(error) {
  if (error.code === "P0001") {
    return `Error: ${startLowercase(error.message)}`;
  }
  return "Error: could not reach the server. Check the internet and try again.";
}

// ---------- The voting code ----------

// Gets the newest names. This also checks that voting is open and the code is
// right. Returns the error, or null if it worked.
async function loadBallot() {
  const { data, error } = await database.rpc("court_ballot", { code_typed: votingCode });
  if (error) {
    return error;
  }
  ballot = data;
  return null;
}

async function saveCode() {
  votingCode = codeForm.elements["voting-code"].value.trim();
  const error = await loadBallot();
  if (error) {
    showMessage(voteMessage, "error", describeError(error));
    return false;
  }

  sessionStorage.setItem("courtVotingCode", votingCode);
  codeForm.reset();
  startNextStudent();
  return false;
}

// ---------- One student's vote ----------

function startNextStudent() {
  clearAnswers();
  showStep("number-step");
}

async function showChoices() {
  const error = await loadBallot();
  if (error) {
    showMessage(voteMessage, "error", describeError(error));
    // Voting closed, or it opened again with a new code.
    if (error.code === "P0001") {
      clearAnswers();
      showStep("code-step");
    }
    return false;
  }

  const grade = Number(numberForm.elements["grade"].value);
  if (!canGradeVote(grade)) {
    showMessage(voteMessage, "error",
      `Error: the ${grade}th grade cannot vote yet, because a list has no names. Tell the ` +
      "person running the voting.");
    return false;
  }

  showGradeNames(grade);
  showStep("choice-step");
  return false;
}

function getVote() {
  return {
    code_typed: votingCode,
    number_typed: numberForm.elements["student-number"].value.trim(),
    voter_grade: Number(numberForm.elements["grade"].value),
    first_choice: choiceForm.elements["first-choice"].value,
    second_choice: choiceForm.elements["second-choice"].value,
  };
}

function showReview() {
  fillReview(getVote());
  showStep("review-step");
  return false;
}

async function submitVote() {
  // Going back in the middle of a save could change the answers.
  goBackButton.disabled = true;
  const { error } = await database.rpc("cast_court_vote", getVote());
  goBackButton.disabled = false;

  // The internet may have failed after the vote was saved. Trying again is safe,
  // because each number can only vote once.
  if (error && error.code !== "P0001") {
    showMessage(voteMessage, "error",
      "Error: could not reach the server. Check the internet and submit again. If it then " +
      "says this number has already voted, your vote was counted.");
    return false;
  }

  if (error) {
    showMessage(voteMessage, "error", describeError(error));
  } else {
    showMessage(voteMessage, "success",
      "Success: your vote was counted. The next student can start.");
  }
  startNextStudent();
  return false;
}

// ---------- Setup ----------

setUpForm(codeForm, voteMessage, saveCode);
setUpForm(numberForm, voteMessage, showChoices);
setUpForm(choiceForm, voteMessage, showReview);
setUpForm(reviewForm, voteMessage, submitVote);

startOverButton.addEventListener("click", function () {
  clearMessage(voteMessage);
  startNextStudent();
});
goBackButton.addEventListener("click", function () {
  clearMessage(voteMessage);
  showStep("choice-step");
});

if (votingCode) {
  startNextStudent();
} else {
  showStep("code-step");
}
