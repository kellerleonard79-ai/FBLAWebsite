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

// ---------- Shared by both forms ----------

function resetForm(form, messageBox) {
  form.reset();
  clearMessage(messageBox);
  form.querySelectorAll(".field-error").forEach((error) => error.textContent = "");
  form.querySelectorAll("[aria-invalid]").forEach((field) => field.removeAttribute("aria-invalid"));
}

// Closing in the middle of a save could mix up two rows, so wait until it ends.
// js/forms.js turns the save button off during a save.
function setUpClosing(dialog, cancelButton) {
  const isSaving = () => dialog.querySelector("button[type='submit']").disabled;

  cancelButton.addEventListener("click", function () {
    if (!isSaving()) {
      dialog.close();
    }
  });
  // The browser sends "cancel" when someone presses Escape.
  dialog.addEventListener("cancel", function (event) {
    if (isSaving()) {
      event.preventDefault();
    }
  });
}

// "single" gives an error if no row was saved. Without it, a blocked update would
// look like it worked.
function saveRow(tableName, row, editedRow) {
  const table = database.from(tableName);
  const request = editedRow ? table.update(row).eq("id", editedRow.id) : table.insert(row);
  return request.select("id").single();
}

function showSaveError(messageBox) {
  showMessage(messageBox, "error",
    "Error: this was not saved. Check your internet and try again. If it still does not " +
    "work, reload the page.");
}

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
    showSaveError(accountMessage);
    return false;
  }

  accountDialog.close();
  await showAccountChanges("Success: the account was saved.");
  return false;
}

// ---------- Transaction form ----------

// Today's date where the member is, written like 2026-01-31.
function getToday() {
  return new Date().toLocaleDateString("en-CA");
}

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
    showSaveError(transactionMessage);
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
