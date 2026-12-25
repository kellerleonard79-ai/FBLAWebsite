// Starts the Officer Handoff page: checks who may use it, loads the handoffs, and shows
// the parts for this person. The rest is in the other files that start with "handoff-".
//
// Members typed most of what this page shows, so these files only use textContent for
// it, never innerHTML. That way typed code cannot run.

const handoffMessage = document.querySelector("#handoff-message");

// The other handoff files use this.
let currentMember = null;

function showLoadError() {
  showMessage(handoffMessage, "error",
    "Error: the handoffs could not load. Check your internet and reload the page.");
}

// One person can be more than one of these, such as an admin who is a new officer.
async function showHandoffs() {
  const { data: handoffs, error } = await loadHandoffs();
  if (error) {
    showLoadError();
    return;
  }

  const ownHandoff = findOwnHandoff(handoffs);
  document.querySelector("#new-officer").hidden = !ownHandoff;
  if (ownHandoff) {
    await showNewOfficer(ownHandoff);
  }
  await showOldOfficer(handoffs);
  if (currentMember.role === "Admin") {
    showAllHandoffs(handoffs);
    await loadStartChoices();
  }
}

// js/confirm-dialog.js calls this after an admin started a handoff.
async function showChanges(messageText) {
  showMessage(handoffMessage, "success", messageText);
  try {
    // An admin can give away their own position, so load their own details again too.
    currentMember = await getMember();
    await showHandoffs();
  } catch (error) {
    console.error(error);
    showLoadError();
  }
  focusHeading(document.querySelector("#all-handoffs-title"), handoffMessage);
}

async function startPage() {
  currentMember = await memberReady;
  if (!currentMember) {
    return;
  }

  // The menu link has the same rule.
  if (!canUseLink({ handoffOnly: true }, currentMember)) {
    showOnly(`<h1 class="page-title">Officer Handoff</h1>
      <p role="status">You do not have a handoff. This page is for new officers who took
      over a position, officers whose term just ended, and admins.</p>`);
    return;
  }
  await showHandoffs();
}

startPage();
