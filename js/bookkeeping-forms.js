// The pop-up forms that add or edit an account or a transaction.

const accountDialog = document.querySelector("#account-dialog");
const accountForm = document.querySelector("#account-form");
const accountMessage = document.querySelector("#account-message");
const transactionDialog = document.querySelector("#transaction-dialog");
const transactionForm = document.querySelector("#transaction-form");
const transactionMessage = document.querySelector("#transaction-message");

// The row being edited. It is null while adding a new one.
let editedAccount = null;
let editedTransaction = null;

// ---------- Account form ----------

function prepareAccountForm(account) {
  editedAccount = account;
  resetForm(accountForm, accountMessage);
  document.querySelector("#account-dialog-title").textContent =
    account ? "Edit account" : "Add an account";

  if (account) {
    accountForm.elements["account-name"].value = account.name;
    accountForm.elements["account-description"].value = account.description;
    accountForm.elements["account-balance"].value = account.starting_balance;
  }
}

function openAccountForm(account, button) {
  prepareAccountForm(account);
  button.dataset.opens = "account-dialog";
  openDialog(button);
}

async function saveAccount() {
  const row = {
    name: accountForm.elements["account-name"].value.trim(),
    description: accountForm.elements["account-description"].value.trim(),
    starting_balance: accountForm.elements["account-balance"].value,
  };
  const { error } = await saveRow("bookkeeping_accounts", row, editedAccount);
  if (error) {
    showMessage(accountMessage, "error", saveErrorText);
    return false;
  }

  accountDialog.close();
  await showAccountChanges("Success: the account was saved.");
  return false;
}

// ---------- Transaction form ----------

function prepareTransactionForm(transaction) {
  editedTransaction = transaction;
  resetForm(transactionForm, transactionMessage);
  document.querySelector("#transaction-dialog-title").textContent =
    transaction ? "Edit transaction" : "Add a transaction";
  transactionForm.elements["transaction-date"].value = getToday();

  if (transaction) {
    transactionForm.elements["transaction-type"].value = transaction.type;
    transactionForm.elements["transaction-amount"].value = transaction.amount;
    transactionForm.elements["transaction-date"].value = transaction.transaction_date;
    transactionForm.elements["transaction-note"].value = transaction.note;
  }
}

function openTransactionForm(transaction, button) {
  prepareTransactionForm(transaction);
  button.dataset.opens = "transaction-dialog";
  openDialog(button);
}

async function saveTransaction() {
  const row = {
    type: transactionForm.elements["transaction-type"].value,
    amount: transactionForm.elements["transaction-amount"].value,
    transaction_date: transactionForm.elements["transaction-date"].value,
    note: transactionForm.elements["transaction-note"].value.trim(),
  };
  // A transaction always stays in the account it was added to.
  if (!editedTransaction) {
    row.account_id = shownAccount.id;
  }

  const { error } = await saveRow("bookkeeping_transactions", row, editedTransaction);
  if (error) {
    showMessage(transactionMessage, "error", saveErrorText);
    return false;
  }

  transactionDialog.close();
  await showTransactionChanges("Success: the transaction was saved.");
  return false;
}

// ---------- Setup ----------

setUpForm(accountForm, accountMessage, saveAccount);
setUpForm(transactionForm, transactionMessage, saveTransaction);
setUpClosing(accountDialog, document.querySelector("#account-cancel"));
setUpClosing(transactionDialog, document.querySelector("#transaction-cancel"));

// js/dialogs.js opens the pop-ups for these two buttons.
document.querySelector("#add-account-button")
  .addEventListener("click", () => prepareAccountForm(null));
document.querySelector("#add-transaction-button")
  .addEventListener("click", () => prepareTransactionForm(null));
