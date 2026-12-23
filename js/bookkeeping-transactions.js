// Loads the transactions of one account and shows them in a table.

const transactionsSection = document.querySelector("#transactions-section");

// The account whose transactions are showing, or null.
let shownAccount = null;
let transactions = [];

// Without a time, the browser would treat the date as London time, and show the
// day before in Florida.
function formatDate(date) {
  return new Date(`${date}T00:00`).toLocaleDateString("en-US", { dateStyle: "medium" });
}

function describeTransaction(transaction) {
  const amount = formatMoney(transaction.amount);
  return `${transaction.type}, ${amount}, ${formatDate(transaction.transaction_date)}`;
}

// Supabase sends at most 1,000 rows at a time, so keep asking until none are left.
async function loadAllTransactions(accountId) {
  const rows = [];
  let newRows;

  do {
    const { data, error } = await database
      .from("bookkeeping_transactions")
      .select("*, added_by_name")
      .eq("account_id", accountId)
      .order("transaction_date", { ascending: false })
      .order("added_at", { ascending: false })
      // Keeps the order the same every time, so no row is skipped or repeated.
      .order("id")
      .range(rows.length, rows.length + 999);
    if (error) {
      throw error;
    }
    newRows = data;
    rows.push(...newRows);
  } while (newRows.length > 0);

  return rows;
}

function makeTransactionRow(transaction) {
  const row = document.createElement("tr");
  addText(row, "td", formatDate(transaction.transaction_date));
  addText(row, "td", transaction.type);
  addText(row, "td", formatMoney(transaction.amount)).className = "number";

  // Lets long text wrap, so the table does not get very wide.
  const note = addText(row, "td", transaction.note);
  note.style.whiteSpace = "pre-wrap";
  note.style.overflowWrap = "anywhere";
  note.style.minWidth = "12rem";

  addText(row, "td", describeAdder(transaction)).style.whiteSpace = "normal";
  if (canManage) {
    const buttons = document.createElement("div");
    buttons.className = "button-row";
    // Keeps the two buttons side by side.
    buttons.style.flexWrap = "nowrap";
    const description = describeTransaction(transaction);
    addButton(buttons, "Edit", description, (button) => openTransactionForm(transaction, button));
    addButton(buttons, "Delete", description, (button) => askToDeleteTransaction(transaction, button));
    addText(row, "td", "").append(buttons);
  }
  return row;
}

function showTransactions() {
  document.querySelector("#transaction-rows").replaceChildren(...transactions.map(makeTransactionRow));
  document.querySelector("#transaction-table").hidden = transactions.length === 0;
  document.querySelector("#export-button").disabled = transactions.length === 0;
  document.querySelector("#transaction-count").textContent = transactions.length === 0
    ? "This account has no transactions yet."
    : `Transactions: ${transactions.length}. Balance: ${formatMoney(shownAccount.balance)}`;
}

async function loadTransactions() {
  const account = shownAccount;
  let rows;

  try {
    rows = await loadAllTransactions(account.id);
  } catch (error) {
    console.error(error);
    showMessage(transactionsMessage, "error",
      "Error: the transactions could not load. Check your internet and reload the page.");
    return;
  }

  // Someone may have chosen a different account while this one was loading.
  if (account === shownAccount) {
    transactions = rows;
    showTransactions();
  }
}

function hideTransactions() {
  shownAccount = null;
  transactions = [];
  transactionsSection.hidden = true;
}

// Runs when someone presses "Transactions" on an account's card.
async function openAccount(account) {
  shownAccount = account;
  transactions = [];
  clearMessage(transactionsMessage);
  showTransactions();
  document.querySelector("#transaction-count").textContent = "Loading the transactions.";

  const title = document.querySelector("#transactions-title");
  title.textContent = `Transactions: ${account.name}`;
  transactionsSection.hidden = false;
  // The table is below the cards, so take everyone there.
  title.focus();
  await loadTransactions();
}
