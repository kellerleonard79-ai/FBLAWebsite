// Shows one election's details, and the buttons that open and close its voting.

const openVotingBox = document.querySelector("#open-voting-box");
const closeVotingBox = document.querySelector("#close-voting-box");

const votingStyles = {
  "Not open yet": "label", "Open": "label label-success", "Closed": "label label-main",
};

function showElection() {
  document.querySelector("#details-title").textContent = shownElection.name;
  const status = document.querySelector("#voting-status");
  status.textContent = shownElection.voting;
  status.className = votingStyles[shownElection.voting];

  document.querySelector("#election-deadline").textContent =
    `Filing deadline: ${formatDeadline(shownElection.filing_deadline)}`;
  document.querySelector("#election-changes").textContent =
    `Position changes allowed: ${shownElection.changes_allowed}`;
  document.querySelector("#election-rules").textContent = shownElection.rules;

  // The database refuses these at the wrong time too.
  document.querySelector("#edit-election-box").hidden = !isBeforeVoting();
  openVotingBox.hidden = !isBeforeVoting();
  closeVotingBox.hidden = shownElection.voting !== "Open";
}

// Nobody can vote in a race that has no approved candidates.
function listEmptyRaces() {
  return races
    .filter((race) => !candidates.some((candidate) =>
      candidate.race_id === race.id && candidate.status === "Approved"))
    .map((race) => race.position);
}

function askToOpenVoting(button) {
  const emptyRaces = listEmptyRaces();
  const warning = emptyRaces.length > 0
    ? ` Warning: these races have no approved candidates: ${emptyRaces.join(", ")}.`
    : "";
  askFirst({
    title: "Open voting?",
    text: `After this, races and applications cannot change.${warning}`,
    buttonText: "Open voting",
    action: () => database.rpc("open_voting", { which_election: shownElection.id }),
    successText: "Success: voting is open.",
    part: "details",
  }, button);
}

function askToCloseVoting(button) {
  askFirst({
    title: "Close voting?",
    text: "This shows the results to admins. You cannot open voting again in this election.",
    buttonText: "Close voting",
    action: () => database.rpc("close_voting", { which_election: shownElection.id }),
    successText: "Success: voting is closed.",
    part: "details",
  }, button);
}

function askToDeleteElection(button) {
  askFirst({
    title: "Delete this election?",
    text: `${shownElection.name}. This also deletes its races and interview times. You cannot ` +
      "undo this.",
    buttonText: "Delete election",
    action: () => deleteRow("elections", shownElection.id),
    successText: "Success: the election was deleted.",
    part: "details",
  }, button);
}

openVotingBox.querySelector("button")
  .addEventListener("click", (event) => askToOpenVoting(event.currentTarget));
closeVotingBox.querySelector("button")
  .addEventListener("click", (event) => askToCloseVoting(event.currentTarget));
document.querySelector("#delete-election-button")
  .addEventListener("click", (event) => askToDeleteElection(event.currentTarget));
