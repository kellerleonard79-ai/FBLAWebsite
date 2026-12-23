// Starts the SGA Accounts page: checks who may use it and loads the accounts.
// The rest is in account-list.js, account-form.js, and account-delete.js.
//
// Officers typed what this page shows, so these files only use textContent for it,
// never innerHTML. That way typed code cannot run.

const accountsMessage = document.querySelector("#accounts-message");

// The other account files use this.
let currentMember = null;

// These roles use the whole list. The adviser has the Admin role.
const wholeListRoles = ["Executive Officer", "Admin"];

// The database checks this too. Here it only decides which buttons to show.
function canChangeAccounts() {
  return wholeListRoles.includes(currentMember.role);
}

function showLoadError() {
  showMessage(accountsMessage, "error",
    "Error: the accounts could not load. Check your internet and reload the page.");
}

// The database only sends the accounts that this person may see.
async function loadAccounts() {
  const { data, error } = await database.from("sga_accounts").select("*").order("name");
  if (error) {
    showLoadError();
    return;
  }
  showAccounts(data);
}

// Loads the accounts again after one was saved or deleted.
async function showChanges(messageText) {
  showMessage(accountsMessage, "success", messageText);
  await loadAccounts();
  // The button that was pressed may be gone, so move keyboard focus to the list.
  document.querySelector("#accounts-title").focus();
}

// Tells an old officer what they can still see, and until when. js/permissions.js
// fills in oldTerms, which is empty for everyone else.
function showOldOfficerMessage() {
  const executiveTerm = currentMember.oldTerms.find((term) => wholeListRoles.includes(term.role));
  if (executiveTerm) {
    showOldAccess(executiveTerm, "this list");
  } else if (currentMember.oldTerms.length > 0) {
    showOldAccess(currentMember.oldTerms[0], "your old position's part of this list");
  }
}

async function startAccounts() {
  currentMember = await memberReady;
  if (!currentMember) {
    return;
  }

  const isOfficer = canChangeAccounts() || currentMember.role === "Class Officer";
  const wasOfficer = currentMember.oldTerms.length > 0;
  if (!isOfficer && !wasOfficer) {
    showOnly(`<h1 class="page-title">SGA Accounts</h1>
      <p role="status">Only officers can see SGA's accounts.</p>`);
    return;
  }

  if (canChangeAccounts()) {
    // Nobody can fill in the form without the list of positions.
    if (!await showPositionChoices()) {
      showLoadError();
      return;
    }
    document.querySelector("#add-account").hidden = false;
  } else {
    showOldOfficerMessage();
  }
  await loadAccounts();
}

startAccounts();
