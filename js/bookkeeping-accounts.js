// Loads the bookkeeping accounts and shows them as cards.

let accounts = [];

function formatMoney(amount) {
  return amount.toLocaleString("en-US", { style: "currency", currency: "USD" });
}

// The name is empty if the person deleted their account.
function describeAdder(row) {
  const date = new Date(row.added_at).toLocaleDateString("en-US", { dateStyle: "medium" });
  return `${row.added_by_name || "a former member"} on ${date}`;
}

function addText(parent, tagName, text) {
  const element = document.createElement(tagName);
  element.textContent = text;
  parent.append(element);
  return element;
}

// "description" tells screen reader users which account or transaction the
// button is for, because "Edit" alone does not.
function addButton(parent, text, description, whenClicked) {
  const button = addText(parent, "button", text);
  button.type = "button";
  button.className = "button button-secondary button-small";
  button.setAttribute("aria-label", `${text} ${description}`);
  button.addEventListener("click", () => whenClicked(button));
}

function makeAccountCard(account) {
  const card = document.createElement("article");
  card.className = "card";
  addText(card, "h3", account.name);
  if (account.description) {
    addText(card, "p", account.description);
  }

  const balance = addText(card, "p", "Balance: ");
  addText(balance, "strong", formatMoney(account.balance));
  addText(card, "p", `Starting balance: ${formatMoney(account.starting_balance)}`);
  addText(card, "p", `Added by ${describeAdder(account)}`);

  const buttons = document.createElement("div");
  buttons.className = "button-row";
  addButton(buttons, "Transactions", `for ${account.name}`, () => openAccount(account));
  if (canManage) {
    addButton(buttons, "Edit", account.name, (button) => openAccountForm(account, button));
    addButton(buttons, "Delete", account.name, (button) => askToDeleteAccount(account, button));
  }
  card.append(buttons);
  return card;
}

function showAccounts() {
  document.querySelector("#account-list").replaceChildren(...accounts.map(makeAccountCard));
  document.querySelector("#account-count").textContent =
    accounts.length === 0 ? "There are no accounts yet." : `Accounts: ${accounts.length}`;
}

// The database works out each balance. See 005_bookkeeping.sql.
async function loadAccounts() {
  const { data, error } = await database
    .from("bookkeeping_accounts")
    .select("*, balance, added_by_name")
    .order("name");
  if (error) {
    showMessage(accountsMessage, "error",
      "Error: the accounts could not load. Check your internet and reload the page.");
    return;
  }

  accounts = data;
  showAccounts();
}
