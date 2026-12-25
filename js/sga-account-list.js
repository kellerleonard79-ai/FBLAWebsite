// Shows each SGA account as a card.

// The Officer Handoff page uses these two as well. The label includes the account's name,
// because "Open" alone does not tell a screen reader user which account it is for.
function addAccountLink(parent, account) {
  const link = addOpenLink(parent, "Open", account.link);
  link.setAttribute("aria-label", `Open: ${account.name}`);
}

function addAccountDetails(card, account) {
  addText(card, "p", `Position in charge: ${account.position}`);
  addText(card, "p", `Login: ${account.login_name}`);
  addText(card, "h4", "How to get access");
  // Keeps the new lines that the officer typed.
  addText(card, "p", account.access_notes).style.whiteSpace = "pre-wrap";
}

function makeCard(account) {
  const card = document.createElement("article");
  card.className = "card";
  addText(card, "h3", account.name);
  addAccountDetails(card, account);

  const buttons = addText(card, "div", "");
  buttons.className = "button-row";
  addAccountLink(buttons, account);
  if (canChangeAccounts()) {
    addButton(buttons, "Edit", account.name, (button) => openEditForm(account, button));
    addButton(buttons, "Delete", account.name, (button) => askToDeleteAccount(account, button));
  }
  return card;
}

function showAccounts(accounts) {
  document.querySelector("#account-list").replaceChildren(...accounts.map(makeCard));

  const emptyLine = document.querySelector("#no-accounts");
  emptyLine.hidden = accounts.length > 0;
  emptyLine.textContent = canChangeAccounts()
    ? "There are no accounts yet."
    : "There are no accounts for you to see yet.";
}
