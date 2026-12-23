// Asks before deleting an account or a transaction, then deletes it.

const deleteDialog = document.querySelector("#delete-dialog");
const deleteForm = document.querySelector("#delete-form");
const deleteMessage = document.querySelector("#delete-message");

// What the question is about: the table, the row's id, and what to do afterward.
let rowToDelete = null;

function openDeleteQuestion(title, name, warning, button) {
  document.querySelector("#delete-title").textContent = title;
  document.querySelector("#delete-name").textContent = name;
  document.querySelector("#delete-warning").textContent = warning;
  clearMessage(deleteMessage);
  button.dataset.opens = "delete-dialog";
  openDialog(button);
}

function askToDeleteAccount(account, button) {
  rowToDelete = {
    table: "bookkeeping_accounts",
    id: account.id,
    showChanges: () => showAccountChanges("Success: the account was deleted."),
  };
  openDeleteQuestion("Delete this account?", account.name,
    "This also deletes all of its transactions. You cannot undo this.", button);
}

function askToDeleteTransaction(transaction, button) {
  rowToDelete = {
    table: "bookkeeping_transactions",
    id: transaction.id,
    showChanges: () => showTransactionChanges("Success: the transaction was deleted."),
  };
  openDeleteQuestion("Delete this transaction?", describeTransaction(transaction),
    "The account's balance will change. You cannot undo this.", button);
}

async function deleteRow() {
  // "single" gives an error if no row was deleted.
  const { error } = await database
    .from(rowToDelete.table)
    .delete()
    .eq("id", rowToDelete.id)
    .select("id")
    .single();
  if (error) {
    showMessage(deleteMessage, "error",
      "Error: this was not deleted. Check your internet and try again. If it still does " +
      "not work, reload the page.");
    return false;
  }

  deleteDialog.close();
  await rowToDelete.showChanges();
  return false;
}

setUpForm(deleteForm, deleteMessage, deleteRow);
setUpClosing(deleteDialog, document.querySelector("#delete-cancel"));
