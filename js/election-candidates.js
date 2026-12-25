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
  const { full_name: name, grade } = candidate.members;
  const line = addText(item, "p", `${name}, ${grade ? `${grade}th grade` : "no grade"} `);
  addStatusLabel(line, candidate.status);
  addText(item, "p", candidate.interview_times
    ? `Interview: ${describeInterview(candidate.interview_times)}`
    : "Interview: not booked");
}

function addJudgeTools(item, candidate) {
  const name = candidate.members.full_name;
  addText(item, "p", describeScore(candidate));
  if (candidate.interview_scores && candidate.interview_scores.notes) {
    addText(item, "p", `Notes: ${candidate.interview_scores.notes}`).className = "typed-text";
  }

  const buttons = addText(item, "div", "");
  buttons.className = "button-row space-medium";
  addButton(buttons, "Open endorsement", name, () => openEndorsement(candidate));
  addButton(buttons, "Interview score", name, (button) => openScoreForm(candidate, button));
  if (isBeforeVoting() && candidate.status !== "Approved") {
    addButton(buttons, "Approve", name, (button) => approve(candidate, button));
  }
  if (isBeforeVoting() && candidate.status !== "Rejected") {
    addButton(buttons, "Reject", name, (button) => askToReject(candidate, button));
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

function saveReview(candidate, newStatus) {
  return database.rpc("review_candidate", {
    which_candidate: candidate.id, new_status: newStatus,
  });
}

async function approve(candidate, button) {
  clearPageMessages();
  // Stops a second press while the first one is still working.
  button.disabled = true;
  const { error } = await saveReview(candidate, "Approved");
  if (error) {
    button.disabled = false;
    showMessage(racesMessage, "error", describeError(error));
    button.focus();
    return;
  }

  await showChanges(`Success: ${candidate.members.full_name} is approved.`, "races");
}

function askToReject(candidate, button) {
  const name = candidate.members.full_name;
  askFirst({
    title: "Reject this candidate?",
    text: `${name} will not be on the ballot, and cannot change their application. You can ` +
      "still approve them until voting opens.",
    buttonText: "Reject",
    action: () => saveReview(candidate, "Rejected"),
    successText: `Success: ${name} is not approved.`,
    part: "races",
  }, button);
}

function openEndorsement(candidate) {
  clearPageMessages();
  openStoredFile("endorsements", candidate.endorsement_path, "the endorsement", racesMessage);
}
