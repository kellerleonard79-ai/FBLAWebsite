// Starts the bookkeeping page: checks permission, and shows changes after a save
// or delete. The rest is in the other files that start with "bookkeeping-".
//
// Members typed most of what this page shows, so these files only use
// textContent for it, never innerHTML. That way typed code cannot run.

const accountsMessage = document.querySelector("#accounts-message");
const transactionsMessage = document.querySelector("#transactions-message");

// This only decides which buttons show. The database enforces the rule.
let canManage = false;

// Balances may have changed, so this loads the accounts again too.
async function reloadEverything() {
  await loadAccounts();
  if (!shownAccount) {
    return;
  }

  const account = accounts.find((one) => one.id === shownAccount.id);
  if (!account) {
    hideTransactions();
    return;
  }
  shownAccount = account;
  document.querySelector("#transactions-title").textContent = `Transactions: ${account.name}`;
  await loadTransactions();
}

// The button that was pressed may be gone, so these two move keyboard focus to
// the heading above the change.
async function showAccountChanges(text) {
  clearMessage(transactionsMessage);
  showMessage(accountsMessage, "success", text);
  await reloadEverything();
  focusHeading(document.querySelector("#accounts-title"), accountsMessage);
}

async function showTransactionChanges(text) {
  clearMessage(accountsMessage);
  showMessage(transactionsMessage, "success", text);
  await reloadEverything();
  focusHeading(document.querySelector("#transactions-title"), transactionsMessage);
}

async function startBookkeeping() {
  const member = await memberReady;
  if (!member) {
    return;
  }

  const oldTerm = findOldTerm(member, "view_bookkeeping");
  if (oldTerm) {
    showOldAccess(oldTerm, "the bookkeeping records");
  } else if (!member.permissions.includes("view_bookkeeping")) {
    showOnly(`<h1 class="page-title">Bookkeeping</h1>
      <p role="status">Your role cannot use bookkeeping.</p>`);
    return;
  }

  canManage = member.permissions.includes("manage_bookkeeping");
  document.querySelector("#add-account").hidden = !canManage;
  document.querySelector("#add-transaction").hidden = !canManage;
  document.querySelector("#actions-heading").hidden = !canManage;
  await loadAccounts();
}

startBookkeeping();
