// Shows the candidates in each race, and lets admins approve or reject them and open
// their endorsements. js/election-score.js saves interview scores.

const racesMessage = document.querySelector("#races-message");

// ---------- Showing the candidates ----------

function describeScore(candidate) {
  const saved = candidate.interview_scores;
  // An empty score is not a zero.
  const hasScore = saved && saved.score !== null;
  return hasScore ? `Interview score: ${saved.score} out of 100` : "Interview score: none yet";
}

function addCandidateDetails(item, candidate) {
  const line = addText(item, "p", `${candidate.members.full_name}, grade ` +
    `${candidate.members.grade || "none"} `);
  addStatusLabel(line, candidate.status);
  addText(item, "p", candidate.interview_times
    ? `Interview: ${describeInterview(candidate.interview_times)}`
    : "Interview: not booked");
}

function addJudgeTools(item, candidate) {
  const name = candidate.members.full_name;
  addText(item, "p", describeScore(candidate));
  if (candidate.interview_scores && candidate.interview_scores.notes) {
    // Keeps the new lines that the admin typed.
    addText(item, "p", `Notes: ${candidate.interview_scores.notes}`).style.whiteSpace = "pre-wrap";
  }

  const buttons = addText(item, "div", "");
  buttons.className = "button-row";
  buttons.style.marginBottom = "1rem";
  addButton(buttons, "Open endorsement", name, () => openEndorsement(candidate));
  addButton(buttons, "Interview score", name, (button) => openScoreForm(candidate, button));
  if (isBeforeVoting() && candidate.status !== "Approved") {
    addButton(buttons, "Approve", name, (button) => review(candidate, "Approved", button));
  }
  if (isBeforeVoting() && candidate.status !== "Rejected") {
    addButton(buttons, "Reject", name, (button) => review(candidate, "Rejected", button));
  }
}

// js/election-races.js calls this for each race.
function addCandidates(card, race) {
  const candidatesInRace = candidates.filter((candidate) => candidate.race_id === race.id);
  if (candidatesInRace.length === 0) {
    addText(card, "p", "Nobody has applied yet.");
    return;
  }

  const list = addText(card, "ul", "");
  candidatesInRace.forEach(function (candidate) {
    const item = addText(list, "li", "");
    addCandidateDetails(item, candidate);
    if (!isRunningIn(race)) {
      addJudgeTools(item, candidate);
    }
  });
}

// ---------- What the buttons do ----------

async function review(candidate, newStatus, button) {
  clearPageMessages();
  // Stops a second press while the first one is still working.
  button.disabled = true;
  const { error } = await database.rpc("review_candidate", {
    which_candidate: candidate.id, new_status: newStatus,
  });
  if (error) {
    button.disabled = false;
    showMessage(racesMessage, "error", describeError(error));
    button.focus();
    return;
  }

  const result = newStatus === "Approved" ? "approved" : "not approved";
  await showChanges(`Success: ${candidate.members.full_name} is ${result}.`, "races");
}

// The link works for 60 seconds, which is only meant to be enough to open it.
async function openEndorsement(candidate) {
  clearPageMessages();
  const { data, error } = await database.storage
    .from("endorsements")
    .createSignedUrl(candidate.endorsement_path, 60);
  if (error) {
    showMessage(racesMessage, "error", "Error: the endorsement could not open. Check your " +
      "internet, reload the page, and try again.");
    return;
  }
  location.assign(data.signedUrl);
}
