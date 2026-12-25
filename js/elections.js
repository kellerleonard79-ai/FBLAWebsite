// Starts the elections page, where admins run an election: checks permission, loads
// the election they choose, and shows changes after a save. The rest is in the other
// files that start with "election-".
//
// Members typed most of what this page shows, so these files only use textContent
// for it, never innerHTML. That way typed code cannot run.

const electionMessage = document.querySelector("#election-message");
const electionChoice = document.querySelector("#election-choice");

// The other election files use these.
let currentMember = null;
let elections = [];
let shownElection = null;
let races = [];
let candidates = [];

// Applications and races can only change before voting opens.
function isBeforeVoting() {
  return shownElection.voting === "Not open yet";
}

// The database checks this too. Here it only decides which buttons to show.
function isRunningIn(race) {
  return candidates.some((candidate) =>
    candidate.race_id === race.id && candidate.member_id === currentMember.id);
}

function showLoadError() {
  showMessage(electionMessage, "error",
    "Error: the election could not load. Check your internet and reload the page.");
}

// ---------- Loading ----------

async function loadElection() {
  const election = shownElection;
  const findRows = (tableName, columns) =>
    database.from(tableName).select(columns).eq("election_id", election.id);

  const [raceRows, candidateRows, timeRows] = await Promise.all([
    findRows("races", "*, race_order, race_winners(candidate_id)").order("race_order"),
    findRows("candidates", "*, members(full_name, grade), interview_scores(score, notes), " +
      "interview_times(interview_date, start_time, end_time)"),
    findRows("interview_times", "*, candidates(members(full_name))")
      .order("interview_date").order("start_time"),
  ]);

  // Someone may have chosen a different election while this one was loading.
  if (election !== shownElection) {
    return;
  }
  if (raceRows.error || candidateRows.error || timeRows.error) {
    showLoadError();
    return;
  }

  races = raceRows.data;
  candidates = candidateRows.data
    .sort((a, b) => a.members.full_name.localeCompare(b.members.full_name));
  showElection();
  showRaces();
  showInterviewTimes(timeRows.data);
  await Promise.all([loadResults(election), loadVoters(election)]);
  document.querySelector("#election-parts").hidden = false;
}

// Loads the list of elections, and then the one that was showing. If there is none,
// or it was deleted, this shows the newest one.
async function loadElections() {
  const { data, error } = await database
    .from("elections").select("*").order("added_at", { ascending: false });
  if (error) {
    showLoadError();
    return;
  }

  elections = data;
  const shownId = shownElection && shownElection.id;
  shownElection = elections.find((one) => one.id === shownId) || elections[0] || null;
  document.querySelector("#no-elections").hidden = shownElection !== null;
  document.querySelector("#choose-election").hidden = shownElection === null;
  if (!shownElection) {
    document.querySelector("#election-parts").hidden = true;
    return;
  }

  electionChoice.replaceChildren(...elections.map((one) => new Option(one.name, one.id)));
  electionChoice.value = shownElection.id;
  await loadElection();
}

// Loads everything again after a change. "part" is the part of the page that changed,
// such as "races". The button that was pressed may be gone, so this moves keyboard
// focus to that part's heading.
async function showChanges(text, part) {
  clearPageMessages();
  await loadElections();
  // The part is hidden if the last election was deleted.
  const isShowing = shownElection !== null;
  const messageBox = isShowing ? document.querySelector(`#${part}-message`) : electionMessage;
  showMessage(messageBox, "success", text);
  focusHeading(document.querySelector(isShowing ? `#${part}-title` : "#elections-title"),
    messageBox);
}

function clearPageMessages() {
  document.querySelectorAll("main [role='alert']").forEach(clearMessage);
}

async function startElections() {
  currentMember = await memberReady;
  if (!currentMember) {
    return;
  }

  if (!currentMember.permissions.includes("manage_elections")) {
    showOnly(`<h1 class="page-title">Elections</h1>
      <p role="status">Only admins can run elections.</p>
      <a class="button" href="/pages/vote.html">Apply and vote</a>`);
    return;
  }

  await loadElections();
}

electionChoice.addEventListener("change", function () {
  clearPageMessages();
  shownElection = elections.find((one) => one.id === electionChoice.value);
  loadElection();
});

startElections();
