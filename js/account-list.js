// Shows each SGA account as a card.

function addText(parent, tagName, text) {
  const element = document.createElement(tagName);
  element.textContent = text;
  parent.append(element);
  return element;
}

// The label includes the account's name, because "Edit" alone does not tell a
// screen reader user which account it is for.
function makeButton(text, account) {
  const button = document.createElement("button");
  button.type = "button";
  button.className = "button button-secondary button-small";
  button.textContent = text;
  button.setAttribute("aria-label", `${text} ${account.name}`);
  return button;
}

// The database only accepts links that start with https://, so none can run code.
function makeOpenLink(account) {
  const link = document.createElement("a");
  link.className = "button button-secondary button-small";
  link.href = account.link;
  link.textContent = "Open";
  link.setAttribute("aria-label", `Open ${account.name}`);
  return link;
}

// The Officer Handoff page uses this too.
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
  buttons.append(makeOpenLink(account));
  if (canChangeAccounts()) {
    const editButton = makeButton("Edit", account);
    editButton.addEventListener("click", () => openEditForm(account, editButton));
    const deleteButton = makeButton("Delete", account);
    deleteButton.addEventListener("click", () => openDeleteQuestion(account, deleteButton));
    buttons.append(editButton, deleteButton);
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
