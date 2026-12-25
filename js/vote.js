// Starts the Apply and Vote page: checks permission, loads the newest election, and
// shows the parts that the member can use right now. The rest is in the other files
// that start with "vote-".
//
// People typed most of what this page shows, so these files only use textContent for
// it, never innerHTML. That way typed code cannot run.

// The other vote files use these.
let currentMember = null;
let election = null;
let races = [];
// The member's own application, or null if they have not applied.
let application = null;

// ---------- Loading ----------

// The newest election is the current one. Returns false if something did not load.
async function loadElection() {
  const { data, error } = await database
    .from("elections").select("*")
    .order("added_at", { ascending: false }).limit(1).maybeSingle();
  election = data;
  if (error || !election) {
    return !error;
  }

  const [raceRows, ownRow] = await Promise.all([
    database.from("races").select("*, race_order").eq("election_id", election.id)
      .order("race_order"),
    // Admins can read every application, so this asks only for their own.
    database.from("candidates")
      .select("*, interview_times(interview_date, start_time, end_time)")
      .eq("election_id", election.id).eq("member_id", currentMember.id).maybeSingle(),
  ]);
  if (raceRows.error || ownRow.error) {
    return false;
  }
  races = raceRows.data;
  application = ownRow.data;
  return true;
}

// ---------- Showing the parts ----------

function describeElection() {
  if (!election || election.voting === "Closed") {
    return "There is no election right now.";
  }
  if (election.voting === "Open") {
    return `${election.name}: voting is open.`;
  }
  return `${election.name}: the filing deadline is ${formatDeadline(election.filing_deadline)}. ` +
    "Voting is not open yet.";
}

async function showPage() {
  const status = document.querySelector("#election-status");
  if (!(await loadElection())) {
    status.textContent = "";
    showMessage(document.querySelector("#election-message"), "error",
      "Error: the election could not load. Check your internet and reload the page.");
    return;
  }

  status.textContent = describeElection();
  const isBeforeVoting = election !== null && election.voting === "Not open yet";
  const isVoting = election !== null && election.voting === "Open";
  document.querySelector("#application-section").hidden = !isBeforeVoting;
  document.querySelector("#interview-section").hidden = !isBeforeVoting || application === null;
  document.querySelector("#ballot-section").hidden = !isVoting;

  if (isBeforeVoting) {
    showApplication();
    await showInterview();
  }
  if (isVoting) {
    await showBallot();
  }
}

// Loads everything again after a change. "part" is the part of the page that changed,
// such as "ballot". The form may be gone, so this moves keyboard focus to that part's
// heading.
async function showChanges(text, part) {
  document.querySelectorAll("main [role='alert']").forEach(clearMessage);
  await showPage();
  const messageBox = document.querySelector(`#${part}-message`);
  showMessage(messageBox, "success", text);
  focusHeading(document.querySelector(`#${part}-title`), messageBox);
}

async function startVoting() {
  currentMember = await memberReady;
  if (!currentMember) {
    return;
  }

  // Follows the same rule as can_take_part in the database.
  if (currentMember.is_adviser || !currentMember.permissions.includes("view_meetings")) {
    showOnly(`<h1 class="page-title">Apply and Vote</h1>
      <p role="status">Only student members can apply and vote.</p>`);
    return;
  }

  await showPage();
}

startVoting();
