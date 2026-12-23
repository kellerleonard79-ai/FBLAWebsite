// Starts the homecoming court page: checks that the member is an admin, and loads
// everything. The rest is in the files that start with "court-".
//
// Admins typed the names on this page, so these files only use textContent for
// them, never innerHTML. That way typed code cannot run.

const courtMessage = document.querySelector("#court-message");

// The other court files use these four.
let currentMember = null;
let titles = [];
let candidates = [];
let voting = null;

function addText(parent, tagName, text) {
  const element = document.createElement(tagName);
  element.textContent = text;
  parent.append(element);
  return element;
}

// P0001 is the database's code for an error message that we wrote ourselves in
// 006_homecoming_court.sql. It can happen when another admin made a change first.
function describeError(error) {
  if (error.code === "P0001") {
    return `Error: ${error.message} Reload the page to see the newest changes.`;
  }
  return "Error: nothing was changed. Check your internet and try again. If it still does " +
    "not work, reload the page.";
}

async function loadCourt() {
  const [titleRows, candidateRows, votingRow] = await Promise.all([
    database.from("court_titles").select("*").order("grade").order("list_number"),
    database.from("court_candidates").select("*").order("sort_order").order("name"),
    database.from("court_voting").select("*").single(),
  ]);
  if (titleRows.error || candidateRows.error || votingRow.error) {
    showMessage(courtMessage, "error",
      "Error: this page could not load. Check your internet and reload the page.");
    return;
  }

  titles = titleRows.data;
  candidates = candidateRows.data;
  voting = votingRow.data;
  showVoting();
  showCandidates();
  await loadResults();
  await loadVoters();
}

// Loads everything again after a change. The button that was pressed may be gone,
// so this moves keyboard focus to the heading above the change.
async function showChanges(text, headingId) {
  showMessage(courtMessage, "success", text);
  await loadCourt();
  document.getElementById(headingId).focus();
}

async function startCourt() {
  currentMember = await memberReady;
  if (!currentMember) {
    return;
  }

  // Homecoming Court has no permission of its own. Only admins manage it.
  if (currentMember.role !== "Admin") {
    showOnly(`<h1 class="page-title">Homecoming Court</h1>
      <p role="status">Only admins can use this page.</p>`);
    return;
  }

  await loadCourt();
}

startCourt();
