// Asks before deleting an account or a transaction. js/delete-dialog.js has the pop-up.

function askToDeleteAccount(account, button) {
  openDeleteQuestion({
    title: "Delete this account?",
    name: account.name,
    warning: "This also deletes all of its transactions. You cannot undo this.",
    action: () => deleteOneRow("bookkeeping_accounts", account.id),
    showChanges: () => showAccountChanges("Success: the account was deleted."),
  }, button);
}

function askToDeleteTransaction(transaction, button) {
  openDeleteQuestion({
    title: "Delete this transaction?",
    name: describeTransaction(transaction),
    warning: "The account's balance will change. You cannot undo this.",
    action: () => deleteOneRow("bookkeeping_transactions", transaction.id),
    showChanges: () => showTransactionChanges("Success: the transaction was deleted."),
  }, button);
}
