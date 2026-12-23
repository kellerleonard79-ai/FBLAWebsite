// Starts the committees page: checks permission and loads the committees.
// The rest is in committee-list.js, committee-form.js, committee-roster.js,
// committee-members.js, and committee-delete.js.
//
// Members typed most of what this page shows, so these files only use
// textContent for it, never innerHTML. That way typed code cannot run.

const committeesMessage = document.querySelector("#committees-message");

// The other committee files use these three. Each committee has a "members" list.
let currentMember = null;
let committees = [];
// Everyone who can be added to a committee. It is empty for people who cannot add.
let activeMembers = [];

// The database checks this too. Here it only decides which buttons to show.
function canManage() {
  return currentMember.permissions.includes("manage_committees");
}

// Returns true if it worked.
async function loadCommittees() {
  const [names, rosters, people] = await Promise.all([
    database.from("committees").select("id, name, description").order("name"),
    database.rpc("committee_rosters"),
    database.rpc("active_members"),
  ]);
  if (names.error || rosters.error || people.error) {
    showMessage(committeesMessage, "error",
      "Error: the committees could not load. Check your internet and reload the page.");
    return false;
  }

  activeMembers = people.data;
  committees = names.data;
  committees.forEach(function (committee) {
    committee.members = rosters.data.filter((member) => member.committee_id === committee.id);
  });
  showCommittees();
  return true;
}

// Loads the committees again after one was saved or deleted.
async function showChanges(messageText) {
  showMessage(committeesMessage, "success", messageText);
  await loadCommittees();
  // The button that was pressed may be gone, so move keyboard focus to the list.
  document.querySelector("#committees-title").focus();
}

async function startCommittees() {
  currentMember = await memberReady;
  if (!currentMember) {
    return;
  }

  // Rosters are lists of names, so they follow the member directory's permission.
  if (!currentMember.permissions.includes("view_directory")) {
    showOnly(`<h1 class="page-title">Committees</h1>
      <p role="status">Your role cannot see the committees.</p>`);
    return;
  }

  document.querySelector("#add-committee").hidden = !canManage();
  await loadCommittees();
}

startCommittees();
