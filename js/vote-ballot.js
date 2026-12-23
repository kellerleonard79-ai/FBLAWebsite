// Shows the ballot, checks the choices with the member, and sends the vote.

const ballotForm = document.querySelector("#ballot-form");
const ballotMessage = document.querySelector("#ballot-message");
const ballotStatus = document.querySelector("#ballot-status");
const reviewDialog = document.querySelector("#review-dialog");
const reviewForm = document.querySelector("#review-form");
const reviewMessage = document.querySelector("#review-message");

// ---------- Showing the ballot ----------

// Each list needs an answer, so nobody misses a race by accident. "Skip this race" is
// an answer too.
function makeRaceField(raceId, rows) {
  const field = document.createElement("div");
  field.className = "field";
  const label = addText(field, "label", rows[0].race_position);
  label.htmlFor = `race-${raceId}`;

  const list = addText(field, "select", "");
  list.id = `race-${raceId}`;
  list.required = true;
  list.dataset.error = "choose a candidate, or skip this race.";
  list.setAttribute("aria-describedby", `race-${raceId}-error`);
  list.add(new Option("Choose one", ""));
  rows.forEach((row) => list.add(new Option(row.full_name, row.candidate_id)));
  list.add(new Option("Skip this race", "skip"));

  const error = addText(field, "p", "");
  error.id = `race-${raceId}-error`;
  error.className = "field-error";
  return field;
}

function showBallotRaces(rows) {
  // A Set keeps one of each race, in the order that the database sent.
  const raceIds = [...new Set(rows.map((row) => row.race_id))];
  document.querySelector("#ballot-races").replaceChildren(...raceIds.map((raceId) =>
    makeRaceField(raceId, rows.filter((row) => row.race_id === raceId))));
}

async function showBallot() {
  const [votes, ballot] = await Promise.all([
    database.from("election_voters").select("election_id").eq("election_id", election.id)
      .eq("member_id", currentMember.id),
    database.rpc("election_ballot"),
  ]);
  if (votes.error || ballot.error) {
    showMessage(ballotMessage, "error",
      "Error: the ballot could not load. Check your internet and reload the page.");
    return;
  }

  const hasVoted = votes.data.length > 0;
  const isEmpty = ballot.data.length === 0;
  ballotForm.hidden = hasVoted || isEmpty;
  ballotStatus.textContent = "";
  if (hasVoted) {
    ballotStatus.textContent = "You have voted. Thank you!";
  } else if (isEmpty) {
    ballotStatus.textContent = "There are no races for your grade in this election.";
  }
  showBallotRaces(ballot.data);
}

// ---------- Sending the vote ----------

function getLists() {
  return [...ballotForm.querySelectorAll("select")];
}

function getChoices() {
  return getLists().map((list) => list.value).filter((value) => value !== "skip");
}

function reviewChoices() {
  if (getChoices().length === 0) {
    showMessage(ballotMessage, "error", "Error: choose at least one candidate.");
    return false;
  }

  document.querySelector("#review-list").replaceChildren(...getLists().map(function (list) {
    const line = document.createElement("li");
    line.textContent = `${list.labels[0].textContent}: ${list.selectedOptions[0].text}`;
    return line;
  }));
  clearMessage(reviewMessage);
  // openDialog sends keyboard focus back to the button afterward.
  const button = ballotForm.querySelector("button");
  button.dataset.opens = "review-dialog";
  openDialog(button);
  return false;
}

async function sendVote() {
  const { error } = await database.rpc("cast_vote", {
    which_election: election.id, choices: getChoices(),
  });
  // The internet may have failed after the vote was saved. Trying again is safe,
  // because each member can only vote once.
  if (error && error.code !== "P0001") {
    showMessage(reviewMessage, "error",
      "Error: could not reach the server. Check your internet and submit again. If it then " +
      "says you have already voted, your vote was counted.");
    return false;
  }
  if (error) {
    showMessage(reviewMessage, "error", describeError(error));
    return false;
  }

  reviewDialog.close();
  await showChanges("Success: your vote was counted.", "ballot");
  return false;
}

setUpForm(ballotForm, ballotMessage, reviewChoices);
setUpForm(reviewForm, reviewMessage, sendVote);
setUpClosing(reviewDialog, document.querySelector("#review-cancel"));
